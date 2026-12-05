#!/usr/bin/env python3
"""Weekly source check (phase 2, P7). Standard library only.

Fetches every https:// source in services.json and jurisdictions.json, sorts each into ok, couldn't check,
broken or moved, hashes each page's visible text, and compares the hashes with the last run's state.json on
the orphan branch facts-watch. Then it writes a markdown report, creates or updates one open issue titled
"Weekly source check", and pushes the new state. It only reads public pages; nothing here is in the app.

Usage:
  python3 scripts/check-sources.py --state-branch facts-watch --issue-label source-check   (the workflow)
  python3 scripts/check-sources.py --dry-run [--state-file state.json] [--url URL ...]      (no git, no GitHub)
"""
import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import socket
import ssl
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from html.parser import HTMLParser
from urllib.parse import urlsplit

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
DATA = os.path.join(ROOT, "Packages", "RMCCore", "Sources", "RMCCore", "Resources", "data")
REPO_URL = "https://github.com/crazymonkey-1470/RememberMeChat"
USER_AGENT = f"RememberMeChat-source-check/1.0 (+{REPO_URL}; weekly check that cited pages still exist)"
TIMEOUT = 20
MAX_BYTES = 5_000_000
RETRY_WAIT = float(os.environ.get("RMC_SOURCE_RETRY_WAIT", "3"))  # seconds before the one retry
ISSUE_TITLE = "Weekly source check"
TWO_PART_SUFFIXES = {"co.uk", "gov.uk", "org.uk", "ac.uk", "com.au", "gov.au", "co.jp", "europa.eu"}

# Pages whose text changes on every run for trivial reasons (a date, a rotating banner). Their "changed"
# result is ignored; broken and moved are still reported. Add a URL with a comment saying why.
IGNORE_CHANGES = {
    # "https://example.com/page",  # shows today's date
}


def collect(data_dir=DATA):
    """Every https:// string in both data files, with where each is used."""
    found = {}

    def walk(value, where):
        if isinstance(value, dict):
            label = value.get("key") or value.get("id")
            here = f"{where} › {label}" if label else where
            for v in value.values():
                walk(v, here)
        elif isinstance(value, list):
            for v in value:
                walk(v, where)
        elif isinstance(value, str):
            for url in re.findall(r"https://[^\s\"'<>)]+", value):
                found.setdefault(url.rstrip(".,;"), set()).add(where)

    for name in ("services.json", "jurisdictions.json"):
        with open(os.path.join(data_dir, name), encoding="utf-8") as f:
            walk(json.load(f), name)
    return {url: sorted(places) for url, places in sorted(found.items())}


class VisibleText(HTMLParser):
    SKIP = {"script", "style", "nav", "footer", "noscript", "template", "svg", "head"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.skip = 0
        self.stack = []
        self.main, self.body = [], []
        self.in_main = 0

    def handle_starttag(self, tag, attrs):
        if tag in ("br", "img", "meta", "link", "input", "hr", "wbr", "source"):
            return
        self.stack.append(tag)
        if tag in self.SKIP:
            self.skip += 1
        if tag in ("main", "article"):
            self.in_main += 1

    def handle_endtag(self, tag):
        if tag not in self.stack:
            return
        while self.stack:
            top = self.stack.pop()
            if top in self.SKIP:
                self.skip -= 1
            if top in ("main", "article"):
                self.in_main -= 1
            if top == tag:
                break

    def handle_data(self, data):
        if self.skip > 0:
            return
        self.body.append(data)
        if self.in_main > 0:
            self.main.append(data)

    def text(self):
        chosen = self.main if "".join(self.main).strip() else self.body
        return re.sub(r"\s+", " ", " ".join(chosen)).strip()


def page_hash(raw, content_type):
    if "html" in (content_type or "") or raw.lstrip()[:15].lower().startswith((b"<!doctype", b"<html")):
        parser = VisibleText()
        try:
            parser.feed(raw.decode("utf-8", errors="replace"))
            parser.close()
        except Exception:  # a malformed page still gets a hash of its bytes
            return hashlib.sha256(raw).hexdigest()
        return hashlib.sha256(parser.text().encode("utf-8")).hexdigest()
    return hashlib.sha256(raw).hexdigest()


def site(host):
    host = (host or "").lower().rstrip(".")
    if host.startswith("www."):
        host = host[4:]
    if re.fullmatch(r"[\d.]+|\[[0-9a-f:]+\]", host) or "." not in host:
        return host
    parts = host.split(".")
    return ".".join(parts[-3:]) if ".".join(parts[-2:]) in TWO_PART_SUFFIXES else ".".join(parts[-2:])


def fetch_once(url):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "text/html,*/*;q=0.8"})
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
            raw = response.read(MAX_BYTES)
            return {"code": response.status, "finalUrl": response.geturl(),
                    "hash": page_hash(raw, response.headers.get("Content-Type"))}
    except urllib.error.HTTPError as e:
        return {"code": e.code, "finalUrl": e.geturl() or url}
    except urllib.error.URLError as e:
        reason = e.reason
        if isinstance(reason, (socket.gaierror, ssl.SSLError, ssl.CertificateError)):
            return {"code": None, "error": f"{type(reason).__name__}: {reason}", "fatal": True}
        if isinstance(reason, (socket.timeout, TimeoutError)):
            return {"code": None, "error": "timed out"}
        return {"code": None, "error": str(reason)}
    except (socket.timeout, TimeoutError):
        return {"code": None, "error": "timed out"}
    except Exception as e:  # anything else is reported, not fatal to the run
        return {"code": None, "error": f"{type(e).__name__}: {e}"}


def classify(url, result):
    code = result.get("code")
    if code is None:
        return "broken" if result.get("fatal") else "couldn't check"
    if code in (404, 410) or code >= 500:
        return "broken"
    if not 200 <= code < 300:
        return "couldn't check"  # 401, 403, 429 and other refusals: many help centers block scripts
    if site(urlsplit(result.get("finalUrl") or url).hostname) != site(urlsplit(url).hostname):
        return "moved"
    return "ok"


def check(url, sleep=time.sleep):
    result = fetch_once(url)
    if result.get("code") is None or result["code"] >= 500 or result["code"] == 429:
        sleep(RETRY_WAIT)
        result = fetch_once(url)
    result["status"] = classify(url, result)
    result.pop("fatal", None)
    return result


def compare(results, previous):
    """Marks ok pages whose text changed since the last run. On the first run nothing is changed."""
    old = (previous or {}).get("results", {})
    for url, r in results.items():
        before = old.get(url, {})
        r["changed"] = bool(r.get("hash") and before.get("hash") and r["hash"] != before["hash"]
                            and url not in IGNORE_CHANGES)
    return results


def report(results, places, previous, now):
    def line(url, r):
        detail = []
        if r.get("code"):
            detail.append(f"HTTP {r['code']}")
        if r.get("error"):
            detail.append(r["error"])
        if r["status"] == "moved":
            detail.append(f"now at {r.get('finalUrl')}")
        used = ", ".join(places.get(url, [])) or "given on the command line"
        return f"- {url} ({'; '.join(detail) or 'ok'}). Used in: {used}"

    sections = [
        ("Broken", "The page is gone or the site failed. Find the new page, or a new source, and update the data file.",
         [u for u, r in results.items() if r["status"] == "broken"]),
        ("Moved", "The address now leads to a different site. Check that it's still the company's own page.",
         [u for u, r in results.items() if r["status"] == "moved"]),
        ("Changed (needs a human look)", "The page's text changed since the last check. Read it and see whether a fact the app states changed.",
         [u for u, r in results.items() if r.get("changed")]),
        ("Couldn't check", "The site refused a script (often 403 or 429) or timed out. That isn't an error; check these by hand now and then.",
         [u for u, r in results.items() if r["status"] == "couldn't check"]),
    ]
    counts = {s: sum(1 for r in results.values() if r["status"] == s) for s in ("ok", "broken", "moved", "couldn't check")}
    unchecked = counts["couldn't check"]
    changed = sum(1 for r in results.values() if r.get("changed"))
    out = [f"# {ISSUE_TITLE}", "",
           f"Checked {len(results)} source links on {now} (UTC). "
           f"ok {counts['ok']}, broken {counts['broken']}, moved {counts['moved']}, couldn't check {unchecked}, "
           f"changed {changed}.", ""]
    if previous is None:
        out += ["This is the first run, so nothing is marked as changed yet.", ""]
    for title, help_text, urls in sections:
        out.append(f"## {title} ({len(urls)})")
        out.append(help_text if urls else "None.")
        out += [line(u, results[u]) for u in urls]
        out.append("")
    out += ["How to act on this: [docs/FACTS-REVIEW.md](" + REPO_URL + "/blob/HEAD/docs/FACTS-REVIEW.md).", ""]
    return "\n".join(out)


def gh(args, payload=None):
    """Calls `gh api` (REST). Returns (ok, parsed JSON or text)."""
    cmd = ["gh", "api", *args]
    if payload is not None:
        cmd += ["--input", "-"]
    proc = subprocess.run(cmd, input=json.dumps(payload) if payload is not None else None,
                          capture_output=True, text=True)
    try:
        body = json.loads(proc.stdout) if proc.stdout.strip() else None
    except json.JSONDecodeError:
        body = proc.stdout
    return proc.returncode == 0, body


def repo_name():
    if os.environ.get("GITHUB_REPOSITORY"):
        return os.environ["GITHUB_REPOSITORY"]
    url = git("remote", "get-url", "origin", check=False).stdout.strip()
    return "/".join(re.sub(r"\.git$", "", url).split("/")[-2:])


def update_issue(repo, label, body):
    ok, _ = gh([f"repos/{repo}/labels/{label}"])
    if not ok:
        gh([f"repos/{repo}/labels", "-X", "POST"],
           {"name": label, "color": "c5def5", "description": "The weekly check of the app's cited sources"})
    ok, issues = gh([f"repos/{repo}/issues?state=open&labels={label}&per_page=100"])
    existing = [i for i in (issues or []) if isinstance(i, dict) and i.get("title") == ISSUE_TITLE
                and "pull_request" not in i] if ok else []
    if existing:
        number = existing[0]["number"]
        ok, _ = gh([f"repos/{repo}/issues/{number}", "-X", "PATCH"], {"body": body})
    else:
        ok, created = gh([f"repos/{repo}/issues", "-X", "POST"], {"title": ISSUE_TITLE, "body": body, "labels": [label]})
        number = created.get("number") if ok and isinstance(created, dict) else None
    print(f"Issue {'#' + str(number) if number else ''} {'updated' if ok else 'NOT updated'}.")
    return ok


def git(*args, cwd=None, check=True):
    """Runs git in the repo (ROOT, read at call time) or in `cwd`; on failure the error says what git said."""
    proc = subprocess.run(["git", *args], cwd=cwd or ROOT, capture_output=True, text=True)
    if check and proc.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} failed: {proc.stderr.strip()}")
    return proc


def read_state_branch(branch):
    """Returns (whether the branch exists, the last state or None)."""
    if git("fetch", "--quiet", "origin", branch, check=False).returncode != 0:
        return False, None
    shown = git("show", "FETCH_HEAD:state.json", check=False)
    return True, (json.loads(shown.stdout) if shown.returncode == 0 else None)


def push_state_branch(branch, state, text, exists):
    work = tempfile.mkdtemp(prefix="facts-watch-")
    try:
        if exists:
            git("worktree", "add", "--detach", work, "FETCH_HEAD")
        else:
            git("worktree", "add", "--detach", work)
            git("checkout", "--orphan", branch, cwd=work)
            git("rm", "-rf", "--quiet", ".", cwd=work, check=False)
        with open(os.path.join(work, "state.json"), "w", encoding="utf-8") as f:
            json.dump(state, f, indent=2, sort_keys=True)
            f.write("\n")
        with open(os.path.join(work, "report.md"), "w", encoding="utf-8") as f:
            f.write(text)
        git("add", "state.json", "report.md", cwd=work)
        git("-c", "user.name=github-actions[bot]", "-c", "user.email=41898282+github-actions[bot]@users.noreply.github.com",
            "commit", "--quiet", "-m", f"Source check {state['checkedAt']}", cwd=work)
        git("push", "--quiet", "origin", f"HEAD:refs/heads/{branch}", cwd=work)
        print(f"Pushed the new state to {branch}.")
    finally:
        git("worktree", "remove", "--force", work, check=False)
        shutil.rmtree(work, ignore_errors=True)


def main():
    parser = argparse.ArgumentParser(description="Check every source link the app cites.")
    parser.add_argument("--state-branch", default="facts-watch")
    parser.add_argument("--issue-label", default="source-check")
    parser.add_argument("--dry-run", action="store_true", help="no git and no GitHub: print the report only")
    parser.add_argument("--state-file", help="with --dry-run: read the last state from, and write the new one to, this file")
    parser.add_argument("--url", action="append", help="check these URLs instead of the data files' (for tests)")
    parser.add_argument("--report", help="also write the report to this file")
    args = parser.parse_args()

    places = {u: [] for u in args.url} if args.url else collect()
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M")
    branch_exists, previous = False, None
    if args.dry_run:
        if args.state_file and os.path.exists(args.state_file):
            with open(args.state_file, encoding="utf-8") as f:
                previous = json.load(f)
    else:
        branch_exists, previous = read_state_branch(args.state_branch)
    results = compare({url: check(url) for url in places}, previous)
    text = report(results, places, previous, now)
    print(text)
    if args.report:
        with open(args.report, "w", encoding="utf-8") as f:
            f.write(text)
    state = {"checkedAt": now, "results": results}
    if args.dry_run:
        if args.state_file:
            with open(args.state_file, "w", encoding="utf-8") as f:
                json.dump(state, f, indent=2, sort_keys=True)
        return 0
    issue_ok = update_issue(repo_name(), args.issue_label, text)
    push_state_branch(args.state_branch, state, text, exists=branch_exists)
    return 0 if issue_ok else 1


if __name__ == "__main__":
    sys.exit(main())
