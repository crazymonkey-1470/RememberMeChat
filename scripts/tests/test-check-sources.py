#!/usr/bin/env python3
"""Tests scripts/check-sources.py against a local http.server, with no internet (phase 2, P7).

Runs the script twice in --dry-run mode with a state file: the first run marks nothing as changed, then a
page's main text changes and the second run reports it, while a change only in nav, footer or script doesn't.
Also covers ok, broken (404, 500 after one retry, DNS), couldn't check (403, 429), moved (a redirect to a
different host) and a same-site redirect, and that collect() finds every source in the data files.
"""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "check-sources.py")
for name in ("http_proxy", "https_proxy", "HTTP_PROXY", "HTTPS_PROXY", "all_proxy", "ALL_PROXY"):
    os.environ.pop(name, None)
os.environ["no_proxy"] = os.environ["NO_PROXY"] = "*"
os.environ["RMC_SOURCE_RETRY_WAIT"] = "0"

spec = importlib.util.spec_from_file_location("check_sources", SCRIPT)
cs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cs)

PAGE = {"main": "Memory is on by default.", "nav": "Home", "script": "var t = 1;"}
HITS = {}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send(self, code, body=b"", headers=None):
        self.send_response(code)
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        HITS[self.path] = HITS.get(self.path, 0) + 1
        assert "RememberMeChat" in self.headers.get("User-Agent", ""), "the user agent names the project"
        port = self.server.server_address[1]
        if self.path == "/ok":
            html = (f"<html><head><title>x</title><script>{PAGE['script']}</script></head><body>"
                    f"<nav>{PAGE['nav']}</nav><main><h1>Help</h1><p>{PAGE['main']}</p></main><footer>2026</footer></body></html>")
            self.send(200, html.encode(), {"Content-Type": "text/html; charset=utf-8"})
        elif self.path == "/gone":
            self.send(404)
        elif self.path == "/blocked":
            self.send(403)
        elif self.path == "/busy":
            self.send(429)
        elif self.path == "/error":
            self.send(500)
        elif self.path == "/away":
            self.send(302, headers={"Location": f"http://localhost:{port}/ok"})
        elif self.path == "/same":
            self.send(301, headers={"Location": "/ok"})
        else:
            self.send(404)


failures = []


def expect(name, condition):
    if not condition:
        failures.append(name)
        print("FAIL: " + name)


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
threading.Thread(target=server.serve_forever, daemon=True).start()
base = f"http://127.0.0.1:{server.server_address[1]}"
urls = [f"{base}/{p}" for p in ("ok", "gone", "blocked", "busy", "error", "away", "same")] + ["https://nothing-here.invalid/page"]

with tempfile.TemporaryDirectory() as tmp:
    state_file = os.path.join(tmp, "state.json")

    def run():
        args = [sys.executable, SCRIPT, "--dry-run", "--state-file", state_file]
        for u in urls:
            args += ["--url", u]
        proc = subprocess.run(args, capture_output=True, text=True, env=os.environ, timeout=120)
        expect(f"--dry-run exits 0 (stderr: {proc.stderr[-300:]})", proc.returncode == 0)
        with open(state_file, encoding="utf-8") as f:
            return proc.stdout, json.load(f)["results"]

    report, results = run()
    status = {u.rsplit("/", 1)[-1]: r["status"] for u, r in results.items()}
    expect("200 is ok", status["ok"] == "ok")
    expect("404 is broken", status["gone"] == "broken")
    expect("403 is couldn't check", status["blocked"] == "couldn't check")
    expect("429 is couldn't check", status["busy"] == "couldn't check")
    expect("500 is broken", status["error"] == "broken")
    expect("500 is retried once", HITS.get("/error") == 2)
    expect("a redirect to another host is moved", status["away"] == "moved")
    expect("a same-site redirect is ok", status["same"] == "ok")
    expect("a DNS failure is broken", status["page"] == "broken")
    expect("the first run marks nothing changed", not any(r["changed"] for r in results.values()))
    expect("the first run says so", "first run" in report)
    expect("the report has every section", all(s in report for s in ("## Broken", "## Moved", "## Changed", "## Couldn't check")))

    PAGE["nav"], PAGE["script"] = "Start", "var t = 2;"
    report, results = run()
    expect("a nav or script change isn't a change", not results[f"{base}/ok"]["changed"])

    PAGE["main"] = "Memory is off by default."
    report, results = run()
    expect("a main text change is reported", results[f"{base}/ok"]["changed"])
    expect("the changed page is listed", f"## Changed (needs a human look) (" in report and f"{base}/ok (HTTP 200)" in report)

server.shutdown()

# The state branch: created on the first run, updated after. Uses a temporary local "origin", never GitHub.
with tempfile.TemporaryDirectory() as tmp:
    def git(*args, cwd=tmp):
        return subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True, check=True).stdout
    git("init", "-q", "--bare", "origin.git")
    git("init", "-q", "work")
    work = os.path.join(tmp, "work")
    git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "--allow-empty", "-m", "init", cwd=work)
    git("remote", "add", "origin", os.path.join(tmp, "origin.git"), cwd=work)
    saved_root, cs.ROOT = cs.ROOT, work
    try:
        # Safety: every git call below must run in the temporary repo, whose only remote is the local origin.git.
        assert cs.git("rev-parse", "--show-toplevel").stdout.strip() == os.path.realpath(work)
        assert cs.git("remote", "get-url", "origin").stdout.strip() == os.path.join(tmp, "origin.git")
        exists, previous = cs.read_state_branch("watch-test")
        expect("no state branch at first", not exists and previous is None)
        cs.push_state_branch("watch-test", {"checkedAt": "t1", "results": {"u": {"hash": "a"}}}, "# one\n", exists)
        exists, previous = cs.read_state_branch("watch-test")
        expect("the first run creates the state branch", exists and previous["checkedAt"] == "t1")
        cs.push_state_branch("watch-test", {"checkedAt": "t2", "results": {"u": {"hash": "b"}}}, "# two\n", exists)
        exists, previous = cs.read_state_branch("watch-test")
        expect("a later run updates it", previous["checkedAt"] == "t2")
        log = git("--git-dir", os.path.join(tmp, "origin.git"), "log", "--format=%s", "watch-test").split("\n")
        expect("the branch keeps one commit per run, with no code", log[:2] == ["Source check t2", "Source check t1"]
               and git("--git-dir", os.path.join(tmp, "origin.git"), "ls-tree", "--name-only", "watch-test").split() == ["report.md", "state.json"])
        expect("the temporary worktree is removed", git("worktree", "list", cwd=work).count("\n") == 1)
    finally:
        cs.ROOT = saved_root

sources = cs.collect()
expect("collect finds the data files' sources", len(sources) >= 30 and all(u.startswith("https://") for u in sources))
expect("collect says where each is used", all(places for places in sources.values()))
expect("site() groups subdomains", cs.site("help.openai.com") == cs.site("openai.com") and cs.site("a.ico.org.uk") == "ico.org.uk")

print("source check tests: " + ("all passed" if not failures else f"{len(failures)} failed"))
sys.exit(1 if failures else 0)
