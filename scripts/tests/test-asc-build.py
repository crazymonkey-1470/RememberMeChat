#!/usr/bin/env python3
"""Checks that asc.py attaches only the build this run uploaded (Codex audit, Dec 11: with the new build not yet
visible, the previous one was attached). No network, no PyJWT: the API calls are stubbed."""
import importlib.util
import io
import os
import sys
import types
from contextlib import redirect_stdout

sys.modules["jwt"] = types.ModuleType("jwt")
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("asc", os.path.join(HERE, "..", "asc.py"))
asc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(asc)


def build(number, state="VALID"):
    return {"id": f"b{number}", "attributes": {"version": str(number), "processingState": state}}


failures = 0


def expect(name, ok):
    global failures
    if not ok:
        print(f"FAIL: {name}")
        failures += 1


expect("newest when no number is given", asc.pick_build([build(7), build(6)])["id"] == "b7")
expect("the named build", asc.pick_build([build(7), build(6)], "6")["id"] == "b6")
expect("never an older build when the named one is missing", asc.pick_build([build(6), build(5)], "7") is None)

# The build step with build 7 expected while only build 6 is visible: nothing attached, the step fails, no submit.
attached = []
asc.get = lambda path, **params: {"data": [b for b in [build(6)] if b["attributes"]["version"] == params.get("filter[version]", "6")]}
asc.call = lambda method, path, body=None, params=None: attached.append(body) or {}
sync = asc.Sync()
sync.app, sync.version = "app", "ver"
with redirect_stdout(io.StringIO()):
    sync.step("build", lambda: sync.build(False, "7"))
expect("the build step fails", sync.failed == ["build"])
expect("nothing attached", attached == [] and not sync.attached)

print("asc build tests: " + ("all passed" if not failures else f"{failures} failed"))
sys.exit(1 if failures else 0)
