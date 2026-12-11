#!/usr/bin/env python3
"""Checks that the public site answers: the home, privacy and support pages over HTTPS, and GitHub Pages' state.

Usage: python3 scripts/site-check.py   (GH_TOKEN and GITHUB_REPOSITORY, when set, add GitHub Pages' own view)
Runs from the Release workflow (release/request.txt, task "site"). Fails if any of the three pages doesn't load:
App Review opens privacy and support, and the home page is the App Store's marketing link.
"""
import json
import os
import socket
import ssl
import sys
import urllib.error
import urllib.request

HOST = "whataiknows.app"
PAGES_IPS = {"185.199.108.153", "185.199.109.153", "185.199.110.153", "185.199.111.153"}
PAGES = [("home", f"https://{HOST}/"), ("privacy", f"https://{HOST}/privacy/"), ("support", f"https://{HOST}/support/")]


def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "site-check"})
    try:
        with urllib.request.urlopen(req, timeout=20, context=ssl.create_default_context()) as r:
            return r.status, r.read().decode("utf-8", "replace"), r.geturl()
    except urllib.error.HTTPError as e:
        return e.code, "", url
    except (urllib.error.URLError, ssl.SSLError, socket.timeout, OSError) as e:
        return None, str(getattr(e, "reason", e)), url


def main():
    try:
        addrs = sorted({a[4][0] for a in socket.getaddrinfo(HOST, 443)})
        v4 = {a for a in addrs if ":" not in a}
        print(f"DNS {HOST}: {', '.join(addrs)}" + ("" if v4 and v4 <= PAGES_IPS else "  (not all GitHub Pages addresses)"))
    except socket.gaierror as e:
        print(f"DNS {HOST}: doesn't resolve ({e}). Run the 'dns' task, or add the records in docs/CUSTOM-DOMAIN.md.")
    failed = []
    for name, url in PAGES:
        status, body, final = fetch(url)
        ok = status == 200 and "What AI Knows" in body
        note = f"HTTP {status}" if status else f"no answer ({body})"
        print(f"{'ok' if ok else 'FAIL'}: {name} {url} -> {note}" + (f", ended at {final}" if final != url else ""))
        if not ok:
            failed.append(name)
    status, body, final = fetch(f"http://{HOST}/")
    print(f"http://{HOST}/ -> " + (f"HTTP {status}, ended at {final}" if status else f"no answer ({body})"))
    repo, token = os.environ.get("GITHUB_REPOSITORY"), os.environ.get("GH_TOKEN")
    if repo and token:
        req = urllib.request.Request(f"https://api.github.com/repos/{repo}/pages",
                                     headers={"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json"})
        try:
            with urllib.request.urlopen(req, timeout=20) as r:
                p = json.load(r)
            cert = p.get("https_certificate") or {}
            print(f"GitHub Pages: custom domain {p.get('cname')}, status {p.get('status')}, "
                  f"HTTPS enforced {p.get('https_enforced')}, certificate {cert.get('state', 'none yet')}")
        except urllib.error.HTTPError as e:
            print(f"GitHub Pages: couldn't read its settings (HTTP {e.code})")
    if failed:
        sys.exit(f"Not up: the {' and '.join(failed)} page{'s' if len(failed) > 1 else ''} didn't load.")
    print("The site is up.")


if __name__ == "__main__":
    main()
