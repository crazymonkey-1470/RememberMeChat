#!/usr/bin/env python3
"""Syncs the App Store listing to App Store Connect through its API.

Usage: python3 scripts/asc.py [--build N [--wait-for-build]] [--submit]
Runs from the Release workflow (release/request.txt, task "asc"), with the secrets ASC_KEY_ID, ASC_ISSUER_ID and
ASC_KEY_P8 (an Admin team key) and PyJWT + cryptography in a throwaway venv on the runner.

Sets, from the repo: content rights, categories, name, subtitle and privacy policy URL, the age rating answers
(docs/app-store/age_rating.md), copyright, manual release, the description, keywords, promotional text, support
and marketing URLs, the App Review notes (no sign-in), the 6.9-inch screenshots (docs/app-store-screenshots/),
a free price, availability everywhere but China mainland, a processed build, and an internal TestFlight group
with the account holder in it. Each step runs on its own and the end lists what failed and what's left.
The build is the newest processed one, or with --build N, build N and no other: if N isn't there or isn't processed,
nothing is attached and the step fails (an older build was attached in its place before; Codex audit, Dec 11).
With --wait-for-build it waits up to 45 minutes for build N to appear and finish processing. With --submit it then
submits the version for App Review, only if every step passed and a build was attached: only with Andrew's
go-ahead.

App Store Connect's API can't answer App Privacy or the EU trader question, and the reviewer contact details are
Andrew's own: those stay in the web UI. Nothing secret or personal is printed.
"""
import glob
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt  # PyJWT

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
LISTING = os.path.join(ROOT, "docs", "app-store")
SHOTS = os.path.join(ROOT, "docs", "app-store-screenshots")
API = "https://api.appstoreconnect.apple.com"
LOCALE = "en-US"
EXCLUDED_TERRITORIES = {"CHN"}  # China mainland needs a security assessment and an AI-content filing (see DECISIONS)
SCREENSHOT_TYPES = ["APP_IPHONE_67", "APP_IPHONE_69"]  # the 6.9-inch slot; the first one the API accepts is used


class ApiError(Exception):
    def __init__(self, status, errors):
        self.status, self.errors = status, errors
        text = "; ".join(f"{e.get('code', '')}: {e.get('detail') or e.get('title', '')}" for e in errors) or "no detail"
        super().__init__(f"HTTP {status}: {text}")

    def pointers(self):
        return [((e.get("source") or {}).get("pointer") or "") for e in self.errors]


_token = {"value": None, "at": 0}


def token():
    if not _token["value"] or time.time() - _token["at"] > 900:
        now = int(time.time())
        _token["value"] = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200,
                                      "aud": "appstoreconnect-v1"}, os.environ["ASC_KEY_P8"], algorithm="ES256",
                                     headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
        _token["at"] = now
    return _token["value"]


def call(method, path, body=None, params=None):
    url = API + path + ("?" + urllib.parse.urlencode(params) if params else "")
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        try:
            errors = json.load(e).get("errors", [])
        except Exception:
            errors = [{"detail": e.reason}]
        raise ApiError(e.code, errors)


def get(path, **params):
    return call("GET", path, params=params or None)


def patch(rtype, rid, attributes=None, relationships=None):
    data = {"type": rtype, "id": rid}
    if attributes:
        data["attributes"] = attributes
    if relationships:
        data["relationships"] = relationships
    return call("PATCH", f"/v1/{rtype}/{rid}", {"data": data})


def rel(rtype, rid):
    return {"data": {"type": rtype, "id": rid}}


def read(name):
    with open(os.path.join(LISTING, name), encoding="utf-8") as f:
        return f.read().strip()


def marketing_version():
    with open(os.path.join(ROOT, "project.yml"), encoding="utf-8") as f:
        m = re.search(r'MARKETING_VERSION:\s*"?([0-9.]+)', f.read())
    return m.group(1) if m else "1.0"


def bundle_id():
    with open(os.path.join(ROOT, "project.yml"), encoding="utf-8") as f:
        return re.search(r"^\s*BUNDLE_ID:\s*(\S+)", f.read(), re.M).group(1).strip("\"'")


def patch_dropping_unknown(rtype, rid, attributes):
    """PATCHes, and if the API rejects an attribute it doesn't know, drops it and tries again. Returns the dropped."""
    attrs, dropped = dict(attributes), []
    for _ in range(len(attributes) + 1):
        try:
            patch(rtype, rid, attrs)
            return dropped
        except ApiError as e:
            names = [p.rsplit("/", 1)[-1] for p in e.pointers() if p.startswith("/data/attributes/")]
            names = [n for n in names if n in attrs]
            if not names:
                raise
            for n in names:
                attrs.pop(n)
                dropped.append(n)
    raise RuntimeError("too many rejected attributes")


class Sync:
    def __init__(self):
        self.failed, self.todo = [], []
        self.attached = False

    def step(self, name, fn):
        try:
            result = fn()
            print(f"ok: {name}" + (f" ({result})" if result else ""))
        except Exception as e:  # each step on its own: report and go on
            print(f"FAIL: {name}: {e}")
            self.failed.append(name)

    def run(self, wait_for_build, submit, expected=None):
        for var in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8"):
            if not os.environ.get(var):
                sys.exit(f"error: the secret {var} isn't set (repo › Settings › Secrets and variables › Actions).")
        apps = get("/v1/apps", **{"filter[bundleId]": bundle_id()}).get("data", [])
        if not apps:
            sys.exit(f"error: no app with bundle ID {bundle_id()} in App Store Connect (or the key can't see it).")
        self.app = apps[0]["id"]
        print(f"app: {apps[0]['attributes'].get('name')} ({bundle_id()})")
        infos = get(f"/v1/apps/{self.app}/appInfos").get("data", [])
        live = ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_INFO")
        info = next((i for i in infos if (i["attributes"].get("state") or i["attributes"].get("appStoreState")) not in live),
                    infos[0])
        self.info = info["id"]
        versions = get(f"/v1/apps/{self.app}/appStoreVersions", **{"filter[platform]": "IOS", "limit": "20"}).get("data", [])
        version = next((v for v in versions if v["attributes"].get("versionString") == marketing_version()), None)
        if not version:
            sys.exit(f"error: no iOS version {marketing_version()} in App Store Connect.")
        self.version = version["id"]
        print(f"version: {marketing_version()} ({version['attributes'].get('appStoreState') or version['attributes'].get('appVersionState')})")

        self.step("content rights: no third-party content", lambda: patch(
            "apps", self.app, {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}) and None)
        self.step("categories: Utilities, then Productivity", lambda: patch("appInfos", self.info, relationships={
            "primaryCategory": rel("appCategories", "UTILITIES"),
            "secondaryCategory": rel("appCategories", "PRODUCTIVITY")}) and None)
        self.step("name, subtitle and privacy policy URL", self.app_info_localization)
        self.step("age rating answers", self.age_rating)
        self.step("copyright and manual release", lambda: patch("appStoreVersions", self.version, {
            "copyright": read("copyright.txt"), "releaseType": "MANUAL"}) and None)
        self.step("description, keywords, promotional text, support and marketing URLs", self.version_localization)
        self.step("App Review notes, no sign-in", self.review_detail)
        self.step("6.9-inch screenshots", self.screenshots)
        self.step("price: free", self.price)
        self.step("availability: everywhere but China mainland", self.availability)
        self.step("TestFlight internal group with the account holder", self.testflight_group)
        self.step("build", lambda: self.build(wait_for_build, expected))
        self.todo.append("App Privacy › Get Started › 'No, we do not collect data from this app' › Publish (the API can't)")
        self.todo.append("Business › the EU trader question (Digital Services Act), your call (the API can't)")
        if submit:
            if self.failed:
                print("Not submitting: a step above failed.")
            elif not self.attached:
                print("Not submitting: no build was attached.")
            else:
                self.step("submit for App Review", self.submit)
        print()
        if self.failed:
            print("Failed: " + ", ".join(self.failed))
        print("Left in App Store Connect:" + "".join(f"\n- {t}" for t in self.todo))
        return 1 if self.failed else 0

    def app_info_localization(self):
        attrs = {"name": read("name.txt"), "subtitle": read("subtitle.txt"), "privacyPolicyUrl": read("privacy_url.txt")}
        locs = get(f"/v1/appInfos/{self.info}/appInfoLocalizations").get("data", [])
        loc = next((l for l in locs if l["attributes"].get("locale") == LOCALE), None)
        if loc:
            patch("appInfoLocalizations", loc["id"], attrs)
        else:
            call("POST", "/v1/appInfoLocalizations", {"data": {"type": "appInfoLocalizations",
                 "attributes": dict(attrs, locale=LOCALE), "relationships": {"appInfo": rel("appInfos", self.info)}}})

    def age_rating(self):
        decl = get(f"/v1/appInfos/{self.info}/ageRatingDeclaration")["data"]
        none = ["alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
                "horrorOrFearThemes", "matureOrSuggestiveThemes", "medicalOrTreatmentInformation",
                "profanityOrCrudeHumor", "sexualContentGraphicAndNudity", "sexualContentOrNudity",
                "violenceCartoonOrFantasy", "violenceRealistic", "violenceRealisticProlongedGraphicOrSadistic"]
        no = ["gambling", "lootBox", "unrestrictedWebAccess", "advertising", "ageAssurance", "healthOrWellnessTopics",
              "messagingAndChat", "parentalControls", "userGeneratedContent"]
        attrs = {**{k: "NONE" for k in none}, **{k: False for k in no}}
        dropped = patch_dropping_unknown("ageRatingDeclarations", decl["id"], attrs)
        now = get(f"/v1/ageRatingDeclarations/{decl['id']}")["data"]["attributes"]
        unanswered = sorted(k for k, v in now.items() if v is None and k not in ("kidsAgeBand", "ageRatingOverride",
                                                                                   "ageRatingOverrideV2", "koreaAgeRatingOverride"))
        if unanswered:
            self.todo.append("Age rating: answer " + ", ".join(unanswered) + " (None/No; see docs/app-store/age_rating.md)")
        return ("the API doesn't know " + ", ".join(dropped)) if dropped else None

    def version_localization(self):
        attrs = {"description": read("description.txt"), "keywords": read("keywords.txt"),
                 "promotionalText": read("promotional_text.txt"), "supportUrl": read("support_url.txt"),
                 "marketingUrl": read("marketing_url.txt")}
        locs = get(f"/v1/appStoreVersions/{self.version}/appStoreVersionLocalizations").get("data", [])
        loc = next((l for l in locs if l["attributes"].get("locale") == LOCALE), None)
        if loc:
            patch("appStoreVersionLocalizations", loc["id"], attrs)
            self.localization = loc["id"]
        else:
            r = call("POST", "/v1/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations",
                     "attributes": dict(attrs, locale=LOCALE),
                     "relationships": {"appStoreVersion": rel("appStoreVersions", self.version)}}})
            self.localization = r["data"]["id"]

    def review_detail(self):
        attrs = {"notes": read("review_notes.txt"), "demoAccountRequired": False}
        try:
            detail = get(f"/v1/appStoreVersions/{self.version}/appStoreReviewDetail").get("data")
        except ApiError as e:
            if e.status != 404:
                raise
            detail = None
        if detail:
            patch("appStoreReviewDetails", detail["id"], attrs)
        else:
            detail = call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
                          "relationships": {"appStoreVersion": rel("appStoreVersions", self.version)}}})["data"]
        a = detail.get("attributes") or {}
        if not all(a.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")):
            self.todo.append("Version page › App Review Information › Contact Information: your name, phone and email")

    def screenshots(self):
        if not getattr(self, "localization", None):
            raise RuntimeError("no version localization (the step before failed)")
        files = sorted(glob.glob(os.path.join(SHOTS, "*.png")))
        if not files:
            raise RuntimeError("no PNGs in docs/app-store-screenshots/")
        wanted = [(os.path.basename(f), hashlib.md5(open(f, "rb").read()).hexdigest()) for f in files]
        sets = get(f"/v1/appStoreVersionLocalizations/{self.localization}/appScreenshotSets",
                   **{"include": "appScreenshots", "limit": "50"})
        by_id = {x["id"]: x for x in sets.get("included", []) if x["type"] == "appScreenshots"}
        shot_set = next((s for s in sets.get("data", []) if s["attributes"]["screenshotDisplayType"] in SCREENSHOT_TYPES), None)
        if shot_set:
            current = [by_id.get(r["id"]) for r in (shot_set.get("relationships", {}).get("appScreenshots", {}).get("data") or [])]
            have = [((c or {}).get("attributes", {}).get("fileName"), (c or {}).get("attributes", {}).get("sourceFileChecksum"))
                    for c in current]
            states = [((c or {}).get("attributes", {}).get("assetDeliveryState") or {}).get("state") for c in current]
            if have == wanted and all(s == "COMPLETE" for s in states):
                return f"already up to date ({len(files)}, {shot_set['attributes']['screenshotDisplayType']})"
            for c in current:
                if c:
                    call("DELETE", f"/v1/appScreenshots/{c['id']}")
        else:
            last = None
            for display_type in SCREENSHOT_TYPES:
                try:
                    shot_set = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets",
                                    "attributes": {"screenshotDisplayType": display_type},
                                    "relationships": {"appStoreVersionLocalization":
                                                      rel("appStoreVersionLocalizations", self.localization)}}})["data"]
                    break
                except ApiError as e:
                    last = e
            if not shot_set:
                raise last
        ids = []
        for path, (name, md5) in zip(files, wanted):
            data = open(path, "rb").read()
            shot = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots",
                        "attributes": {"fileName": name, "fileSize": len(data)},
                        "relationships": {"appScreenshotSet": rel("appScreenshotSets", shot_set["id"])}}})["data"]
            for op in shot["attributes"]["uploadOperations"]:
                part = data[op["offset"]:op["offset"] + op["length"]]
                req = urllib.request.Request(op["url"], data=part, method=op["method"],
                                             headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                urllib.request.urlopen(req, timeout=120).read()
            patch("appScreenshots", shot["id"], {"uploaded": True, "sourceFileChecksum": md5})
            ids.append(shot["id"])
        call("PATCH", f"/v1/appScreenshotSets/{shot_set['id']}/relationships/appScreenshots",
             {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
        deadline, states = time.time() + 300, {}
        while time.time() < deadline:
            states = {i: get(f"/v1/appScreenshots/{i}")["data"]["attributes"] for i in ids}
            if all((a.get("assetDeliveryState") or {}).get("state") in ("COMPLETE", "FAILED") for a in states.values()):
                break
            time.sleep(10)
        bad = [f"{a.get('fileName')}: {(a.get('assetDeliveryState') or {}).get('errors') or (a.get('assetDeliveryState') or {}).get('state')}"
               for a in states.values() if (a.get("assetDeliveryState") or {}).get("state") != "COMPLETE"]
        if bad:
            raise RuntimeError("not processed: " + "; ".join(bad))
        return f"uploaded {len(ids)} as {shot_set['attributes']['screenshotDisplayType']}"

    def price(self):
        try:
            schedule = get(f"/v1/apps/{self.app}/appPriceSchedule").get("data")
        except ApiError as e:
            if e.status != 404:
                raise
            schedule = None
        if schedule:
            prices = get(f"/v1/appPriceSchedules/{schedule['id']}/manualPrices", include="appPricePoint", limit="5")
            points = [x["attributes"].get("customerPrice") for x in prices.get("included", []) if x["type"] == "appPricePoints"]
            if points and all(float(p) == 0 for p in points):
                return "already free"
        points = get(f"/v1/apps/{self.app}/appPricePoints", **{"filter[territory]": "USA", "limit": "200"}).get("data", [])
        free = next((p for p in points if float(p["attributes"].get("customerPrice") or -1) == 0), None)
        if not free:
            raise RuntimeError("no free price point for the US")
        call("POST", "/v1/appPriceSchedules", {
            "data": {"type": "appPriceSchedules", "relationships": {
                "app": rel("apps", self.app), "baseTerritory": rel("territories", "USA"),
                "manualPrices": {"data": [{"type": "appPrices", "id": "${price0}"}]}}},
            "included": [{"type": "appPrices", "id": "${price0}", "attributes": {"startDate": None},
                          "relationships": {"appPricePoint": rel("appPricePoints", free["id"])}}]})

    def availability(self):
        try:
            current = get(f"/v1/apps/{self.app}/appAvailabilityV2").get("data")
        except ApiError as e:
            if e.status != 404:
                raise
            current = None
        if current:
            tas = get(f"/v2/appAvailabilities/{current['id']}/territoryAvailabilities", include="territory", limit="200")
            changed = []
            for ta in tas.get("data", []):
                territory = ((ta.get("relationships") or {}).get("territory") or {}).get("data", {}).get("id")
                if territory in EXCLUDED_TERRITORIES and ta["attributes"].get("available"):
                    patch("territoryAvailabilities", ta["id"], {"available": False})
                    changed.append(territory)
            return ("turned off " + ", ".join(changed)) if changed else "already set"
        territories = [t["id"] for t in get("/v1/territories", limit="200").get("data", [])]
        call("POST", "/v2/appAvailabilities", {
            "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
                     "relationships": {"app": rel("apps", self.app), "territoryAvailabilities": {
                         "data": [{"type": "territoryAvailabilities", "id": "${%s}" % t} for t in territories]}}},
            "included": [{"type": "territoryAvailabilities", "id": "${%s}" % t,
                          "attributes": {"available": t not in EXCLUDED_TERRITORIES},
                          "relationships": {"territory": rel("territories", t)}} for t in territories]})
        return f"{len(territories) - len(EXCLUDED_TERRITORIES)} of {len(territories)} territories"

    def testflight_group(self):
        groups = get(f"/v1/apps/{self.app}/betaGroups", limit="50").get("data", [])
        group = next((g for g in groups if g["attributes"].get("isInternalGroup")), None)
        if not group:
            group = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups",
                         "attributes": {"name": "Developer", "isInternalGroup": True, "hasAccessToAllBuilds": True},
                         "relationships": {"app": rel("apps", self.app)}}})["data"]
        users = get("/v1/users", limit="50").get("data", [])
        holder = next((u for u in users if "ACCOUNT_HOLDER" in (u["attributes"].get("roles") or [])), None)
        if not holder:
            return f"group '{group['attributes'].get('name')}' ready; add yourself in TestFlight › Internal Testing"
        email = holder["attributes"].get("username") or holder["attributes"].get("email")
        testers = get(f"/v1/betaGroups/{group['id']}/betaTesters", limit="200").get("data", [])
        if any((t["attributes"].get("email") or "").lower() == (email or "").lower() for t in testers):
            return f"you're already in '{group['attributes'].get('name')}'"
        call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters", "attributes": {
            "email": email, "firstName": holder["attributes"].get("firstName"), "lastName": holder["attributes"].get("lastName")},
            "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": group["id"]}]}}}})
        return f"added you to '{group['attributes'].get('name')}'; TestFlight emails you when a build is ready"

    def build(self, wait, expected=None):
        deadline = time.time() + (45 * 60 if wait else 0)
        while True:
            params = {"filter[app]": self.app, "filter[preReleaseVersion.version]": marketing_version(),
                      "sort": "-uploadedDate", "limit": "1"}
            if expected is not None:
                params["filter[version]"] = str(expected)
            b = pick_build(get("/v1/builds", **params).get("data", []), expected)
            state = b["attributes"].get("processingState") if b else None
            if state == "VALID" or time.time() >= deadline:
                break
            which = f"build {expected}" if expected is not None else "the build"
            print(f"  waiting for {which} to process ({state or 'not uploaded yet'})...")
            time.sleep(60)
        if not b:
            if expected is not None:
                raise RuntimeError(f"build {expected} isn't in App Store Connect, so nothing was attached")
            self.todo.append("A build: run the 'testflight' task (release/request.txt)")
            return "no build uploaded yet"
        number = b["attributes"].get("version")
        if state != "VALID":
            if expected is not None:
                raise RuntimeError(f"build {number} is still {state}, so nothing was attached; run 'asc' again once it's processed")
            self.todo.append(f"Build {number} is still {state}; run the 'asc' task again once it's processed")
            return f"build {number} is {state}"
        call("PATCH", f"/v1/appStoreVersions/{self.version}/relationships/build", rel("builds", b["id"]))
        self.attached = True
        encryption = b["attributes"].get("usesNonExemptEncryption")
        return f"build {number} attached (non-exempt encryption: {encryption})"

    def submit(self):
        sub = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                   "relationships": {"app": rel("apps", self.app)}}})["data"]
        call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": rel("reviewSubmissions", sub["id"]), "appStoreVersion": rel("appStoreVersions", self.version)}}})
        patch("reviewSubmissions", sub["id"], {"submitted": True})
        return "submitted"


def pick_build(builds, expected=None):
    """The build to attach from a newest-first list: the first, or with `expected`, that build number and no other."""
    if expected is not None:
        builds = [b for b in builds if str(b["attributes"].get("version")) == str(expected)]
    return builds[0] if builds else None


def main():
    args = sys.argv[1:]
    expected = None
    if "--build" in args:
        i = args.index("--build")
        if i + 1 >= len(args) or not args[i + 1].isdigit():
            sys.exit(__doc__)
        expected = args[i + 1]
        del args[i:i + 2]
    unknown = [a for a in args if a not in ("--wait-for-build", "--submit")]
    if unknown or ("--wait-for-build" in args and expected is None):
        sys.exit(__doc__)
    sys.exit(Sync().run("--wait-for-build" in args, "--submit" in args, expected))


if __name__ == "__main__":
    main()
