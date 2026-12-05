#!/usr/bin/env python3
"""Builds the public transparency site (phase 2, P6) as static HTML. Standard library only.

Usage:
  python3 scripts/build-site.py [--out build/site]
  python3 scripts/build-site.py --check     builds into a temporary folder and verifies it

Reads services.json and jurisdictions.json from the RMCCore resources, the page sources in site/, and
docs/PRIVACY-POLICY.md. Links are relative, because the site is served under /<repo>/. Pages load nothing
from anywhere else and have no JavaScript; --check enforces that, plus titles, descriptions, the CSP meta
tag and that every internal link resolves.
"""
import argparse
import html
import json
import os
import re
import shutil
import sys
import tempfile
from html.parser import HTMLParser
from urllib.parse import quote, urlsplit

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
DATA = os.path.join(ROOT, "Packages", "RMCCore", "Sources", "RMCCore", "Resources", "data")
SITE = os.path.join(ROOT, "site")
REPO_URL = "https://github.com/crazymonkey-1470/RememberMeChat"
CSP = ("default-src 'self'; img-src 'self' data:; style-src 'self'; font-src 'self'; script-src 'none'; "
       "base-uri 'none'; form-action 'none'")
FOOTER = ("This site uses no trackers, cookies or analytics. It's hosted on GitHub Pages, which keeps its own "
          "server logs.")
def copyright_line():
    """The holder and year from LICENSE, so the site matches it."""
    with open(os.path.join(ROOT, "LICENSE"), encoding="utf-8") as f:
        m = re.search(r"Copyright \(c\) (\d{4}) (.+)", f.read())
    return f"© {m.group(1)} {m.group(2).strip()}. The code is open source under the MIT License." if m else ""


NAV = [("", "Home"), ("rights/", "Your rights"), ("verify/", "Verify"), ("support/", "Help"), ("privacy/", "Privacy")]


def load(name):
    with open(os.path.join(DATA, name), encoding="utf-8") as f:
        return json.load(f)


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def esc(text):
    return html.escape(text or "", quote=True)


# A small markdown subset: headings, paragraphs, lists, links, bold, italics, code and bare URLs.
def inline(text):
    out = esc(text)
    out = re.sub(r"`([^`]+)`", r"<code>\1</code>", out)
    out = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", out)
    out = re.sub(r"(?<![*\w])\*([^*\s][^*]*)\*(?![*\w])", r"<em>\1</em>", out)
    out = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)", lambda m: f'<a href="{m.group(2)}">{m.group(1)}</a>', out)
    out = re.sub(r'(?<!href=")(?<!">)(https://[^\s<),]+[^\s<),.])', r'<a href="\1">\1</a>', out)
    return out


def markdown(text):
    blocks, para, items, kind = [], [], [], None

    def flush():
        nonlocal para, items, kind
        if para:
            blocks.append(f"<p>{inline(' '.join(para))}</p>")
            para = []
        if items:
            tag = "ol" if kind == "ol" else "ul"
            blocks.append(f"<{tag}>" + "".join(f"<li>{inline(i)}</li>" for i in items) + f"</{tag}>")
            items, kind = [], None

    for raw in text.splitlines():
        line = raw.rstrip()
        heading = re.match(r"^(#{1,3})\s+(.*)$", line)
        bullet = re.match(r"^\s*[-*]\s+(.*)$", line)
        number = re.match(r"^\s*\d+\.\s+(.*)$", line)
        if not line.strip():
            flush()
        elif line.strip().startswith("{{") and line.strip().endswith("}}"):
            flush()
            blocks.append(line.strip())
        elif heading:
            flush()
            level = len(heading.group(1))
            blocks.append(f"<h{level}>{inline(heading.group(2))}</h{level}>")
        elif bullet or number:
            if para:
                flush()
            new_kind = "ul" if bullet else "ol"
            if kind and kind != new_kind:
                flush()
            kind = new_kind
            items.append((bullet or number).group(1))
        elif items and raw.startswith("  "):
            items[-1] += " " + line.strip()
        else:
            if items:
                flush()
            para.append(line.strip())
    flush()
    return "\n".join(blocks)


def page(path, title, description, body):
    """A full page. `path` is the page's folder relative to the site root ("" for the home page)."""
    depth = path.count("/")
    up = "../" * depth
    current = ' aria-current="page"'
    nav = "".join(f'<li><a href="{up}{href}"{current if href == path else ""}>{esc(name)}</a></li>'
                  for href, name in NAV)
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="{CSP}">
<meta name="referrer" content="no-referrer">
<title>{esc(title)}</title>
<meta name="description" content="{esc(description)}">
<link rel="stylesheet" href="{up}style.css">
</head>
<body>
<a class="skip" href="#main">Skip to content</a>
<header><div class="wrap"><a class="brand" href="{up}">RememberMeChat</a><nav aria-label="Site"><ul>{nav}</ul></nav></div></header>
<main id="main"><div class="wrap">
{body}
</div></main>
<footer><div class="wrap"><p>{esc(FOOTER)}</p><p>Not affiliated with or endorsed by any AI company. Product names are used only to say which assistant a fact is about.</p><p>{esc(copyright_line())} <a href="{REPO_URL}">Source code</a></p></div></footer>
</body>
</html>
"""


def links_list(links):
    return '<ul class="links">' + "".join(f'<li><a href="{esc(url)}">{esc(title)}</a></li>' for title, url in links) + "</ul>"


def ai_page(service, checked):
    key, label, company = service["key"], service["label"], service["company"]
    controls = service["controls"]
    request = service["request"]
    rows = [("Memory", controls.get("memory")), ("Chats", controls.get("chats")), ("Training", controls.get("training")),
            ("Private mode", controls.get("privateMode")), ("Export your data", controls.get("export"))]
    ask = [("How", request.get("steps")), ("Email", request.get("email")), ("Form or portal", request.get("portal")),
           ("Keep in mind", request.get("caveat"))]

    def dl(pairs):
        out = []
        for name, value in pairs:
            if not value:
                continue
            shown = f'<a href="{esc(value)}">{esc(value)}</a>' if value.startswith("https://") else esc(value)
            out.append(f"<dt>{esc(name)}</dt><dd>{shown}</dd>")
        return "<dl>" + "".join(out) + "</dl>"

    issue = (f"{REPO_URL}/issues/new?template=outdated-fact.yml&service={quote(key)}"
             f"&title={quote('Outdated fact: ' + label)}")
    body = f"""<h1>{esc(label)}</h1>
<p class="muted">By {esc(company)}. Checked {esc(checked)}.</p>
<div class="card"><h2>Its memory</h2><p>{esc(service['memory'])}</p></div>
<div class="card"><h2>Its copy of your chats</h2><p>{esc(service['theirCopy'])}</p></div>
<div class="card"><h2>Trained models</h2><p>{esc(service['models'])}</p></div>
<h2>Controls</h2>
{dl(rows)}
<h2>How to ask {esc(company)} for your data</h2>
{dl(ask)}
<h2>Sources</h2>
{links_list([(s['title'], s['url']) for s in service['sources']])}
<p class="muted">Summaries of {esc(company)}'s own pages, checked {esc(checked)}. Things change; the sources are what count.</p>
<p><a class="button" href="{esc(issue)}">Report an outdated fact</a></p>"""
    return page(f"ai/{key}/", f"{label}: what it keeps about you · RememberMeChat",
                f"What {label} keeps about you, what deleting does, and how to ask {company} for your data.", body)


def rights_page(jurisdictions):
    note = re.sub(r"^Not legal advice\.\s*", "", jurisdictions["note"])
    parts = ["<h1>Your privacy rights</h1>",
             '<p class="note">This isn\'t legal advice. It\'s a plain-language summary of each law, with links to official pages.</p>',
             f"<p>{esc(note)} Checked {esc(jurisdictions['lastVerified'])}.</p>"]
    for j in jurisdictions["jurisdictions"]:
        parts.append(f'<div class="card"><h2 id="{esc(j["id"])}">{esc(j["label"])}</h2>')
        if j.get("law"):
            parts.append(f"<p><strong>{esc(j['law'].replace('{State}', 'Your state'))}</strong></p>")
        if j.get("states"):
            parts.append(f"<p>States with a law in effect: {esc(', '.join(j['states']))}.</p>")
        if j.get("statesNotYetInEffect"):
            parts.append(f"<p>Passed but not yet in effect: {esc(', '.join(j['statesNotYetInEffect']))}.</p>")
        parts.append("<h3>What you can ask for</h3><ul>" + "".join(f"<li>{esc(r)}</li>" for r in j["rights"]) + "</ul>")
        deadline = j.get("deadline") or {}
        if deadline.get("text"):
            parts.append(f"<p><strong>Deadline:</strong> {esc(deadline['text'])}.</p>")
        appeal = j.get("appeal") or {}
        if appeal.get("available"):
            days = f", and the company has {appeal['responseDays']} days to answer" if appeal.get("responseDays") else ""
            parts.append(f"<p><strong>Appeal:</strong> if a company says no, you can appeal{esc(days)}.</p>")
        complaint = j.get("complaint") or {}
        if complaint.get("name"):
            name = esc(complaint["name"])
            shown = f'<a href="{esc(complaint["url"])}">{name}</a>' if complaint.get("url") else name
            parts.append(f"<p><strong>Complaints:</strong> {shown}.</p>")
        if j.get("notes"):
            parts.append(f'<p class="muted">{esc(j["notes"])}</p>')
        if j.get("sources"):
            parts.append("<h3>Sources</h3>" + links_list([(u, u) for u in j["sources"]]))
        parts.append("</div>")
    parts.append("<p>This isn't legal advice.</p>")
    return page("rights/", "Your privacy rights · RememberMeChat",
                "Plain-language privacy rights by place: what you can ask an AI company for, deadlines, appeals and complaints.",
                "\n".join(parts))


def build(out):
    services = load("services.json")
    jurisdictions = load("jurisdictions.json")
    known = [s for s in services["services"] if s["key"] != "other"]
    checked = services["lastVerified"]
    if os.path.isdir(out):
        shutil.rmtree(out)
    os.makedirs(out)
    shutil.copy(os.path.join(SITE, "style.css"), os.path.join(out, "style.css"))

    def write(path, content):
        folder = os.path.join(out, path)
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "index.html"), "w", encoding="utf-8") as f:
            f.write(content)

    layers = "\n".join(f'<div class="card"><h3>{esc(l["title"])}</h3><p>{esc(l["text"])}</p></div>'
                       for l in services["general"]["layers"])
    layers += "\n<p class=\"muted\">Sources:</p>" + links_list([(s["title"], s["url"]) for s in services["general"]["sources"]])
    service_list = links_list([(f"{s['label']} ({s['company']}): {s['gist']}", f"ai/{s['key']}/") for s in known])
    home = markdown(read(os.path.join(SITE, "index.md"))).replace("{{layers}}", layers).replace("{{services}}", service_list)
    write("", page("", "RememberMeChat: what your AIs know about you",
                   "A free iPhone app that shows what your AI assistants say they remember about you, and what each AI company keeps.",
                   home))
    for s in known:
        write(f"ai/{s['key']}", ai_page(s, checked))
    write("rights", rights_page(jurisdictions))
    privacy = read(os.path.join(ROOT, "docs", "PRIVACY-POLICY.md"))
    write("privacy", page("privacy/", "Privacy policy · RememberMeChat",
                          "RememberMeChat collects nothing: no account, no analytics, no servers and no internet code.",
                          markdown(privacy)))
    memory_links = ", ".join(f"[{s['label']}](../ai/{s['key']}/)" for s in known)
    write("support", page("support/", "Help · RememberMeChat",
                          "How to import what an AI remembers into RememberMeChat, what to do when it doesn't work, and how to report a problem.",
                          markdown(read(os.path.join(SITE, "support.md")).replace("{{memory_links}}", memory_links))))
    write("verify", page("verify/", "Verify the privacy claims · RememberMeChat",
                         "How to check for yourself that RememberMeChat has no internet code and collects nothing.",
                         markdown(read(os.path.join(SITE, "verify.md")))))
    return out


class PageScan(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.links, self.problems = [], []
        self.title = ""
        self.in_title = False
        self.description = self.csp = False

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == "title":
            self.in_title = True
        if tag == "script":
            self.problems.append("has a <script> tag")
        if tag == "meta" and a.get("name") == "description" and (a.get("content") or "").strip():
            self.description = True
        if tag == "meta" and (a.get("http-equiv") or "").lower() == "content-security-policy" and a.get("content") == CSP:
            self.csp = True
        if tag == "a" and a.get("href"):
            self.links.append(a["href"])
        if tag == "link":
            href = a.get("href") or ""
            if urlsplit(href).scheme or href.startswith("//"):
                self.problems.append(f"loads {href} from elsewhere")
            else:
                self.links.append(href)
        for attr in ("src", "srcset", "poster", "data"):
            value = a.get(attr)
            if value and (urlsplit(value).scheme not in ("", "data") or value.startswith("//")):
                self.problems.append(f"<{tag} {attr}> loads {value} from elsewhere")
        if a.get("style") and re.search(r"url\(\s*['\"]?(https?:)?//", a["style"]):
            self.problems.append("inline style loads something from elsewhere")
        for name in a:
            if name.startswith("on"):
                self.problems.append(f"has an inline {name} handler")

    def handle_endtag(self, tag):
        if tag == "title":
            self.in_title = False

    def handle_data(self, data):
        if self.in_title:
            self.title += data


def check(out):
    problems = []
    pages = []
    for folder, _, files in os.walk(out):
        for name in files:
            path = os.path.join(folder, name)
            rel = os.path.relpath(path, out)
            if name.endswith(".css"):
                css = read(path)
                if "@import" in css or re.search(r"url\(\s*['\"]?(https?:)?//", css):
                    problems.append(f"{rel}: loads something from elsewhere")
            if name.endswith(".html"):
                pages.append(rel)
                scan = PageScan()
                scan.feed(read(path))
                if not scan.title.strip():
                    problems.append(f"{rel}: no title")
                if not scan.description:
                    problems.append(f"{rel}: no description meta tag")
                if not scan.csp:
                    problems.append(f"{rel}: no CSP meta tag")
                problems += [f"{rel}: {p}" for p in scan.problems]
                for href in scan.links:
                    parts = urlsplit(href)
                    if parts.scheme in ("https", "http", "mailto") or href.startswith("#"):
                        if parts.scheme == "http":
                            problems.append(f"{rel}: insecure link {href}")
                        continue
                    if parts.scheme or href.startswith("/"):
                        problems.append(f"{rel}: link {href} isn't relative")
                        continue
                    target = os.path.normpath(os.path.join(os.path.dirname(path), parts.path))
                    if os.path.isdir(target):
                        target = os.path.join(target, "index.html")
                    if not os.path.isfile(target) or not os.path.abspath(target).startswith(os.path.abspath(out)):
                        problems.append(f"{rel}: broken link {href}")
    expected = {"index.html", "rights/index.html", "privacy/index.html", "support/index.html", "verify/index.html"}
    for s in load("services.json")["services"]:
        if s["key"] != "other":
            expected.add(f"ai/{s['key']}/index.html")
    for missing in sorted(expected - set(pages)):
        problems.append(f"missing page {missing}")
    for line in problems:
        print("FAIL: " + line)
    print(f"Checked {len(pages)} pages: " + ("all good." if not problems else f"{len(problems)} problem(s)."))
    return not problems


def main():
    parser = argparse.ArgumentParser(description="Build the RememberMeChat site.")
    parser.add_argument("--out", default=os.path.join(ROOT, "build", "site"))
    parser.add_argument("--check", action="store_true", help="build into a temporary folder and verify it")
    args = parser.parse_args()
    if args.check:
        with tempfile.TemporaryDirectory() as tmp:
            out = build(os.path.join(tmp, "site"))
            return 0 if check(out) else 1
    build(args.out)
    print(f"Built the site in {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
