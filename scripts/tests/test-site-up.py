#!/usr/bin/env python3
"""Checks that site-check.py says the site is down when any page fails, the home page included (Codex audit,
Dec 11: a 404 home page passed). No network: DNS and fetches are stubbed."""
import importlib.util
import io
import os
import socket
import sys
from contextlib import redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("site_check", os.path.join(HERE, "..", "site-check.py"))
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)
check.socket.getaddrinfo = lambda *a, **k: [(socket.AF_INET, 0, 0, "", ("185.199.108.153", 443))]
os.environ.pop("GH_TOKEN", None)


def run(down):
    """True when site-check passes with the pages in `down` answering 404."""
    def fetch(url):
        for name, page in check.PAGES:
            if page == url and name in down:
                return 404, "", url
        return 200, "<title>What AI Knows</title>", url
    check.fetch = fetch
    try:
        with redirect_stdout(io.StringIO()):
            check.main()
        return True
    except SystemExit:
        return False


failures = 0
for down, should_pass in [((), True), (("home",), False), (("privacy",), False), (("support",), False)]:
    if run(down) != should_pass:
        print(f"FAIL: with {down or 'nothing'} down, site-check {'failed' if should_pass else 'passed'}")
        failures += 1
print("site-up tests: " + ("all passed" if not failures else f"{failures} failed"))
sys.exit(1 if failures else 0)
