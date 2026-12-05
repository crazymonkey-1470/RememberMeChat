#!/usr/bin/env python3
"""Reads `xcrun simctl list devices available -j` on stdin and prints the UDID of the
newest iOS runtime's standard 6.1-6.3 inch iPhone (no Plus, Max, SE, mini or Air).
With --name, prints the device name and runtime instead."""
import json, re, sys

data = json.load(sys.stdin)
best = None
for runtime, devices in data.get("devices", {}).items():
    m = re.search(r"iOS-(\d+)-(\d+)(?:-(\d+))?$", runtime)
    if not m:
        continue
    version = tuple(int(x or 0) for x in m.groups())
    for d in devices:
        name = d.get("name", "")
        if not name.startswith("iPhone") or not d.get("isAvailable", True):
            continue
        if re.search(r"Plus|Max|SE|mini|Air", name):
            rank = 0
        elif re.fullmatch(r"iPhone \d+( Pro)?", name):
            rank = 2
        else:
            rank = 1
        num = re.search(r"iPhone (\d+)", name)
        key = (version, rank, int(num.group(1)) if num else 0, " Pro" in name)
        if best is None or key > best[0]:
            best = (key, d["udid"], f"{name} (iOS {'.'.join(map(str, version))})")
if best:
    print(best[2] if "--name" in sys.argv else best[1])
