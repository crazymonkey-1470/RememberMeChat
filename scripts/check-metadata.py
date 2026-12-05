#!/usr/bin/env python3
"""Checks the App Store listing in docs/app-store/ against Apple's limits (phase 2, P5).

Usage: python3 scripts/check-metadata.py
Fails if a file is missing, a field is over its limit, or the name, subtitle or keywords use another
company's product or company name. Prints one line per check.
"""
import os
import re
import sys

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "app-store")
LIMITS = {"name.txt": 30, "subtitle.txt": 30, "promotional_text.txt": 170, "keywords.txt": 100, "description.txt": 4000}
FILES = list(LIMITS) + ["support_url.txt", "marketing_url.txt", "privacy_url.txt", "copyright.txt", "review_notes.txt",
                        "app_privacy.md", "age_rating.md", "export_compliance.md", "category.txt"]
TRADEMARKS = ["ChatGPT", "OpenAI", "Claude", "Anthropic", "Gemini", "Google", "Grok", "xAI", "SpaceXSI", "Copilot", "Microsoft"]


def read(name):
    with open(os.path.join(DIR, name), encoding="utf-8") as f:
        return f.read().strip()


def main():
    failed = False

    def report(ok, line):
        nonlocal failed
        print(("ok: " if ok else "FAIL: ") + line)
        failed = failed or not ok

    for name in FILES:
        path = os.path.join(DIR, name)
        report(os.path.isfile(path) and os.path.getsize(path) > 0, f"{name} exists and isn't empty")
    if failed:
        return 1
    for name, limit in LIMITS.items():
        n = len(read(name))
        report(n <= limit, f"{name}: {n} of {limit} characters")
    for name in ["name.txt", "subtitle.txt", "keywords.txt"]:
        text = read(name)
        hits = [t for t in TRADEMARKS if re.search(r"(?<![A-Za-z])" + re.escape(t) + r"(?![A-Za-z])", text, re.IGNORECASE)]
        report(not hits, f"{name} names no other company or product" + (f" (found {', '.join(hits)})" if hits else ""))
    keywords = read("keywords.txt")
    report(" " not in keywords.replace(", ", ","), "keywords are comma-separated without spaces")
    for name in ["support_url.txt", "marketing_url.txt", "privacy_url.txt"]:
        report(read(name).startswith("https://"), f"{name} is an https URL")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
