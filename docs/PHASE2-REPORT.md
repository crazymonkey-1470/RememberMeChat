# Phase 2 report: from green CI to TestFlight and launch-ready

- **Started:** Sat Dec 5 16:25:17 UTC 2026
- **Ended:** (in progress)

## P0 state at the start
- **Repo:** https://github.com/crazymonkey-1470/RememberMeChat (public)
- **Default branch:** `claude/ios-v1-x5yw7z` (no `main`; Andrew chose to skip it after v1)
- **Branches:** `claude/ios-v1-x5yw7z`, `ci-results`; this run works on `claude/phase2` (created from the default branch, as the brief says when the session's branch is the default)
- **Latest commit at the start:** `50a2637` on `claude/ios-v1-x5yw7z`
- **Last CI result:** PASS on `50a2637` (privacy check, core tests, xcodegen, simulator, xcodebuild test, 17 screenshots, Release build for device, 6.9-inch App Store screenshots)

## Milestones
| Milestone | Status |
|---|---|
| P0 Sync and audit | Done. AUDIT.md lists 11 checks and 11 gaps; both high gaps (app-switcher cover and lock under open sheets; skipped secrets kept in the raw reply) fixed with tests. |
| P1 Identity, encryption line, troubleshooting | Done. Bundle ID, copyright and About; "Your data › Troubleshooting" with the encryption line (screenshot 18). |
| P2 Real-world import hardening | Done. Parser v2 (ordered JSON, fences, repairs, synonyms, salvage, plain lists, refusals), 50-case corpus, fuzzing, and "Review before adding" on every import (screenshots 19–20). |
| P3 Release and device readiness | Done. `check-binary.sh` on the Release build ({{BINARY}}), Release-only behavior test, accessibility audit on six screens (each at the top and after scrolling), contrast test, large-text screenshots 21–23. The first full run of these checks found 16 accessibility issues and that the app was quietly built for iPad too; all fixed on `claude/launch-fixes` (DECISIONS 20:43). |
| P4 TestFlight lane | Ready; only Andrew's Apple setup is missing. Preflight and its tests run in every CI run; no upload (no secrets, no app record). |
| P5 App Store package | Done. Every listing field in `docs/app-store/`, the metadata check in CI, and the 6.9-inch set from the `[appstore]` run. |
| P8 Andrew's checklists | Done. REAL-AI-TEST.md, DEVICE-TEST.md, LAUNCH-CHECKLIST.md (17 steps, merge first); found and fixed a missing "Restore from a backup" on the first screen. |
| P6 Public site | Done in code; live after the merge plus the Pages toggle (turning Pages on is refused from this session). `build-site.py --check` and its tests pass in CI. |
| P7 Source watchdog | Script, offline test and workflow done. Fact re-verification partial: only 3 of the 31 source hosts load from this session; 13 claims confirmed, 3 partly, 2 changed and fixed, 127 left for the weekly check and a human (FACTS-EVIDENCE.md). |
| P9 Report and pull request | This report. Andrew merged the phase 2 pull request (#1) and the share extension (#2) before their CI runs finished; both runs then failed on the new checks above. The fixes, the "Open ChatGPT" prompt link and this report are in the `claude/launch-fixes` pull request. |
| S1 Share extension | Done and merged (#2): Share › RememberMe from any app opens "Review before adding" ([design](design/share-extension.md)). Needs the App Group on both App IDs before TestFlight (checklist step 3). |

## Latest CI report
{{CI_REPORT}}

## Screenshots
- Standard set (iPhone, 23 screens, including 18 troubleshooting, 19–20 review, 21–23 large text): [`ci-results/latest/screenshots/`](https://github.com/crazymonkey-1470/RememberMeChat/tree/ci-results/latest/screenshots)
- App Store 6.9-inch set (8 files, 1320×2868, upload order): [`ci-results/latest/screenshots-6.9/`](https://github.com/crazymonkey-1470/RememberMeChat/tree/ci-results/latest/screenshots-6.9) {{SHOTS_69}}

## Needs you
In order. The full tap-by-tap version is [LAUNCH-CHECKLIST.md](LAUNCH-CHECKLIST.md).
1. **Confirm the inputs left at their defaults:** seller individual; bundle ID `com.andrewjobson.remembermechat` (permanent after the first upload); copyright holder Andrew Jobson; Apple secrets not added; app record not created; site on GitHub Pages.
2. **Merge the `claude/launch-fixes` pull request** into `claude/ios-v1-x5yw7z` once its CI is green (#1 and #2 are already merged). The TestFlight lane, the site and the source check run from the default branch.
3. **Turn on Pages:** Settings › Pages › Source: **GitHub Actions** (the API call to do it is refused from this session). The Site run on the merge failed at "Configure Pages" for that reason. Then Actions › Site › Run workflow, and check https://crazymonkey-1470.github.io/RememberMeChat/ opens. The App Store listing's privacy and support links point there.
4. **Workflow files:** nothing to add by hand. `site.yml` and `facts-check.yml` are on the default branch since the merge.
5. **Run the source check once:** Actions › Source check › Run workflow. It creates the `facts-watch` branch and the "Weekly source check" issue; then it runs every Monday.
6. **Apple setup** (checklist steps 2–6): enroll, register both bundle IDs (the app and `.share`) with the App Group, create the app record, create a Team API key, and add the four secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `APPLE_TEAM_ID`.
7. **Get a TestFlight build:** Actions › iOS › Run workflow › tick **testflight** (checklist step 7). Nothing was uploaded in this run: there are no secrets and no app record.
8. **Device test and real-AI test:** [DEVICE-TEST.md](DEVICE-TEST.md), then [REAL-AI-TEST.md](REAL-AI-TEST.md). Step 16 checks whether ChatGPT and Claude open with the prompt filled in. The master prompt is unchanged until those results come back.
9. **Check the facts this session couldn't reach:** every "couldn't check" row in [FACTS-EVIDENCE.md](FACTS-EVIDENCE.md), including Grok's company name ("SpaceXSI (formerly xAI)", also in the App Review notes). Then bump `lastVerified` per [FACTS-REVIEW.md](FACTS-REVIEW.md).
10. **A lawyer's glance at the request letters** (checklist step 11).
11. **Listing, screenshots, questionnaires, submit** (checklist steps 13–16).

## Deliberate changes to v1 behavior
See [DECISIONS.md](DECISIONS.md), entries from 2026-12-05 16:32 on. The main ones: every import goes through "Review before adding"; the parser accepts far messier replies (and three v1 tests changed to match the brief); a refusal is recognized and explained; skipped secrets are removed from the saved reply; the app-switcher cover and lock sit above every sheet; "Restore from a backup" is on the first screen; two Claude facts were corrected.

## Blockers
[BLOCKERS.md](BLOCKERS.md). Nothing in this run was blocked for more than a few minutes. What this session can't do (turn on Pages, list secrets, reach most fact sources) is in "Needs you".

## Remaining audit items (medium and low)
From [AUDIT.md](AUDIT.md):
- **Medium, #5:** file protection, Face ID, Mail and notifications can only be checked on a device: DEVICE-TEST.md covers them.
- **Low, #7:** after "Tidy up duplicates", re-importing an AI can bring back a merged-away wording.
- **Low, #8:** Map pills stop growing at Dynamic Type xxLarge; at accessibility sizes the Map scrolls instead.
- **Low, #9:** share buttons render their image whenever the sheet redraws, not when tapped.
- **Low, #10:** with no device passcode, "Lock with Face ID" can be turned on but can't lock.

## Next steps
1. Andrew: steps 2–7 of "Needs you", which ends with a TestFlight build on Andrew's phone.
2. Andrew: the device and real-AI tests; send the real-AI results to Claude Code.
3. Claude Code: fix what the real replies break, then decide on master prompt changes.
4. Claude Code: keep or drop the prefill links from DEVICE-TEST step 16, and fix anything the device test finds in the share extension.
5. Andrew: work through the weekly source check issue and FACTS-EVIDENCE.md, then submit for review.
