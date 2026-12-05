#!/usr/bin/env python3
"""Checks that build-site.py --check catches what it should: a script, a remote stylesheet, a broken link,
and a page without its meta tags. Standard library only; no network."""
import importlib.util
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("build_site", os.path.join(HERE, "..", "build-site.py"))
site = importlib.util.module_from_spec(spec)
spec.loader.exec_module(site)

BAD = {
    "a script": '<script>alert(1)</script>',
    "a remote stylesheet": '<link rel="stylesheet" href="https://example.com/x.css">',
    "a remote image": '<img src="https://example.com/x.png" alt="">',
    "a broken link": '<a href="../nowhere/">x</a>',
    "an absolute link": '<a href="/rights/">x</a>',
}
failures = 0
with tempfile.TemporaryDirectory() as tmp:
    out = site.build(os.path.join(tmp, "site"))
    if not site.check(out):
        print("FAIL: a clean build doesn't pass")
        failures += 1
    home = os.path.join(out, "index.html")
    clean = open(home, encoding="utf-8").read()
    for name, snippet in BAD.items():
        with open(home, "w", encoding="utf-8") as f:
            f.write(clean.replace("</main>", snippet + "</main>"))
        if site.check(out):
            print(f"FAIL: --check missed {name}")
            failures += 1
    with open(home, "w", encoding="utf-8") as f:
        f.write(clean.replace('<meta name="description"', '<meta name="x"').replace("Content-Security-Policy", "X"))
    if site.check(out):
        print("FAIL: --check missed missing meta tags")
        failures += 1
print("site check tests: " + ("all passed" if not failures else f"{failures} failed"))
sys.exit(1 if failures else 0)
