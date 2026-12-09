# Overnight audit report: What AI Knows (app + website)

Run: 2026-12-06 22:48 to 2026-12-07 06:28 (EST), branch `audit/overnight`. Nothing was merged into `claude/ios-v1-x5yw7z`.

## Update, 2026-12-09: merged, then fix/trust

`audit/overnight` was fast-forwarded into `claude/ios-v1-x5yw7z` (the identity is final), then the ten trust fixes on `fix/trust` (each with a test that failed before it; details in DECISIONS.md, entries dated 2026-12-09):

- **2a** The pasted reply is never saved; old vaults and backups drop it when read, and the file is rewritten at once.
- **2b** A new reply in parts replaces the old one only when its last part arrives.
- **2c** Every count is of distinct facts; "out of date" is counted apart from "wrong".
- **2d** Forget requests are checked against everything in a reply (unticked facts too, never saved), on every complete reply, with a new "came back" status.
- **2e** Delete everything removes every file the app wrote (unreadable copies and the pending share too), checks, and says what's left.
- **2f** New requests ask only for access unless started from a delete action; "Finish and send" reopens the same draft.
- **2g** Pastes over 3,864,760 bytes (ten times the largest real reply) are refused before reading; replies and settings pastes are read off the main thread.
- **2h** A "Privacy policy" link on the first screen.
- **2i** Debug builds use `app.whataiknows.dev`, `.dev.share` and `group.app.whataiknows.dev`; the team ID comes from the gitignored `Config/Local.xcconfig`; DEVICE-TEST starts with a free Personal Team install.
- **2j** Iowa (90 days, +45 once, appeal) and Utah (45, +45, no appeal) have their own entries; New Jersey cites P.L.2023 c.266 and P.L.2025 c.367.

Tests now: core 156 (was 144), app 37, UI 22.

## Summary (read this on your phone)
1. **TestFlight: GO** once you've enrolled the LLC, registered the bundle IDs and added the 4 secrets. The code builds with no warnings, the analyzer is clean, and every test and check passes (core 144, app 29, UI 20 with 1 Release-only skip; every `scripts/check-*`, the site build and CI).
2. **App Store: NO-GO yet.** The blockers are on your side: the organization enrollment (D-U-N-S), and the site isn't live (no DNS records). The 8 captioned 6.9-inch App Store screenshots are ready in `docs/app-store-screenshots/` (1320×2868, no alpha, made on CI).
3. **Security:** gitleaks found no real secrets in git history (3 hits, all the fake test key). No networking in the app or the extension. Workflows hardened.
4. **Top risk 1:** the share extension had two bugs that only show in a signed build. Safari text was lost, and a Safari link saved the page title as a reply. Both are fixed and tested, but real AI apps may share in yet another way, so test it on the phone (DEVICE-TEST).
5. **Top risk 2:** legal data for "other US states" uses one 45-day deadline for all of them; Iowa and Utah probably differ. See `docs/AUDIT-LAWYER-LIST.md`.
6. **Top risk 3:** nothing has run on a real iPhone yet (Face ID, file protection, Mail, notifications, sharing from real AI apps).
7. **Fixed tonight:** 10 bugs, each with a test or a before/after proof (list below).
8. **Your to-dos:** DNS in Cloudflare › enroll JCS with D-U-N-S › register IDs › 4 secrets › TestFlight › DEVICE-TEST › REAL-AI-TEST › lawyer › approve the merge.
9. **Merge** `audit/overnight` into `claude/ios-v1-x5yw7z` when you're happy. The rename itself is only on this branch, and merging deploys the new site.
10. Full details, open issues and screenshots below.

## What was checked

| Phase | What | Result |
|---|---|---|
| 0 | Catch up on the branch, rename back to "What AI Knows" (with spaces), website theme | Done (`8e96cf9`, `01570e3`) |
| 1 | Spec table: every promised behavior mapped to code and a test | `docs/AUDIT-SPEC-TABLE.md`, 46 rows; 3 gaps fixed, 2 withdrawn |
| 2 | Debug and Release builds, analyzer, every `scripts/check-*` | No warnings, analyzer clean; one script bug fixed |
| 3 | All tests, hostile-input fuzz, time zones, damaged vault | New tests: `HostileInputTests`, `DeadlineTimeZoneTests`, `DamagedVaultTests` |
| 4 | Every screen on the smallest (iPhone 17e) and largest (18 Pro Max) iPhones; share extension; home-screen name | 2 share-extension bugs fixed; screenshots below |
| 5 | Edge cases: largest text sizes, travel, empty and huge input | 1 layout bug fixed (grade card at AX XXXL) |
| 6 | Security: gitleaks, networking, logs, lock, file protection, workflows | Clean; workflows hardened |
| 7 | Accessibility audit (now incl. Stage 1 sheets), launch time, leaks | 3 fixes; no leaks; launch time only roughly (see Performance) |
| 8 | App Store readiness: fields, names, review notes, screenshots | Lengths OK; file names and review notes fixed |
| 9 | Website: build, check, links, CSP, screenshots | Builds and passes `--check` |
| 10 | Accuracy: source links, legal data | 3 moved links followed; 9 legal questions for a lawyer |
| 11 | Fix, re-run everything, CI | Green: final run 47814624815 on `430ad99` (every step, all tests, 41 binary checks). Run 47783853051 on `7c48fe9` made the 8 captioned App Store screenshots. One run in between (47810496370) failed a contrast check on the results card because the audit started while the sheet was still fading in; fixed in `430ad99` (see DECISIONS). |

## Final runs (this Mac, 2026-12-07)
| Run | Result | Log |
|---|---|---|
| Core `swift test` | 144 tests, 0 failures | `build/final/core-tests.log` |
| App unit tests | 29 (9 + 20 in two bundles), 0 failures | `build/final/app-and-ui-tests.log` |
| UI tests | 20, 0 failures, 1 skipped (`testLaunchArgumentsAreIgnored` runs only in Release) | same |
| Grade card before the fix | Hangs past the 5-minute allowance: `** TEST FAILED **`; after the fix it passes in 7.6 s | `build/final/ui-gradebig-before.log` |
| Release simulator build | Succeeded; the only notes are Xcode's App Intents messages | `build/final/release-sim.log` |
| `check-privacy.sh`, `check-metadata.py` | Pass | `build/final/` |
| `tests/test-preflight.sh`, `tests/test-site-check.py`, `tests/test-check-sources.py` | Pass | `build/final/` |
| Site build and `build-site.py --check` | 11 pages, all good | `build/final/site-*.log` |
| `check-sources.py` (dry run) | 41 ok; IBM's TLS chain fails from Python; 3 hosts answer 403 to scripts (open in a browser) | `build/final/sources-report.md` |
| `check-binary.sh` | Run on CI against the Release device build: 41 checks pass | CI report |

Re-run after the last change (only screenshots changed): the checks, site build and core tests in `build/final2/`.

## Bugs fixed tonight
Each has a test that fails before the fix and passes after it, unless it says otherwise.

| # | Bug | Commit | Test |
|---|---|---|---|
| 1 | Sharing selected text from Safari lost it ("Nothing to save"): Safari's plain text can't be loaded as an NSString | `3e15f64` | `PendingShareTests.testSharedTextIsReadInEveryForm` |
| 2 | Sharing a page from Safari saved its title ("Example Domain") as a reply instead of saying "That's a link" | `22b9eb2` | `PendingShareTests.testSafariPageWithATitleIsOnlyALink` |
| 3 | Grade card overflowed the screen at the largest accessibility text size (the tags didn't wrap) | `c0150b9` | UI `testGradeCardFitsTheScreenAtTheLargestTextSize` |
| 4 | Reveal sheet's Close button: only the icon was tappable (44 pt frame outside the button) | `85b2636` | UI accessibility audit `testReveal` |
| 5 | Reveal sheet's big number didn't follow Dynamic Type | `85b2636` | UI accessibility audit `testReveal` |
| 6 | Results card preview was a scaled live view: text read as clipped and couldn't follow Dynamic Type | `85b2636` | UI accessibility audit `testResultsCard` |
| 7 | Backup and export files were named "rememberme…"/"WhatAIKnows…" instead of "What AI Knows …" | `24d385d` | `BackupTests` file-name tests |
| 8 | Three source links had moved (x.ai to spacexsi.com, copilot.microsoft.com to copilot.com) | `d9dec61` | `RequestsTests` portal test; `check-sources.py` |
| 9 | `check-binary.sh` failed a correct build because `plutil` printed the share rule's keys in another order | `30d2208` | Proof: same Release build failed before, passes after (shell script, no unit test) |
| 10 | App Store screenshot captions still described percentages (pre-Stage 1) | `076670a` | Captions read in `make-appstore-shots.py`; checked by eye |

Also changed, not bugs: workflows pinned to SHAs with least privilege (`3d2d4ee`); review notes say Jobson Consulting Services LLC submits the app (`4d36dae`); fuzz time limits for CI's slower debug build (`b49e440`); new tests for damaged vaults, DST and hostile input (`22c9187`); the launch checklist's first step now says to merge this branch.

## Open issues

### Blocker
| # | Issue | Where | Who |
|---|---|---|---|
| B1 | The site isn't live: whataiknows.app has no A/AAAA records (Cloudflare nameservers are set). The listing's privacy and support URLs point there, and Apple's organization enrollment checks the website. | `docs/CUSTOM-DOMAIN.md` | You |
| B2 | Organization enrollment for Jobson Consulting Services LLC needs a D-U-N-S number; nothing can be uploaded until it's approved. | `docs/LAUNCH-CHECKLIST.md` step 2 | You |

### Major
| # | Issue | Where |
|---|---|---|
| M1 | **Fixed Dec 9 (2j)** for Iowa and Utah, from Andrew's check of the statutes. Still for the lawyer: Iowa's 60-day appeal answer, both states' rights lists and complaint bodies, and the other 16 states (AUDIT-LAWYER-LIST items 1-4). | `Packages/RMCCore/Sources/RMCCore/Resources/data/jurisdictions.json` |
| M4 | Issue #4 (Weekly source check) is still open: the new New Jersey, Iowa and Utah links haven't been loaded by the workflow yet. Claude Code couldn't start it (HTTP 403) or reach those sites. Run **Source check** from the Actions tab; close #4 when nothing is broken. Its other items (Copilot and Grok links that moved) weren't part of fix/trust. | `.github/workflows/facts-check.yml`, issue #4 |
| M2 | Nothing has run on a real iPhone: Face ID lock, file protection, Mail, notifications, and sharing from real AI apps (ChatGPT, Claude, Gemini) and Notes. Tonight's two share bugs show the simulator with an unsigned build hides real behavior. | `docs/DEVICE-TEST.md`, `docs/REAL-AI-TEST.md` |
| M3 | Real AI replies have never been imported (AUDIT.md gap 6). | `docs/REAL-AI-TEST.md` |

### Minor
| # | Issue | Where |
|---|---|---|
| m1 | **Fixed Dec 9 (2g):** replies and settings pastes are read in a background task, after a size check. The Tidy duplicates reply is still parsed on the main thread (size-checked; a short list of IDs). | `App/Features/Add/AddAIScreen.swift`, `App/Features/Data/TidyDuplicates.swift` |
| m2 | A request's due date shows in the phone's current time zone, so after flying from New York to Auckland it reads a day later. Same moment, no wrong deadline; pinned by `DeadlineTimeZoneTests.testTravellingDoesntCrashOrGoNegative`. | `Packages/RMCCore/Sources/RMCCore/Profile.swift:3` (`DateText`) |
| m3 | Share card PNGs are rendered on every redraw (AUDIT.md gap 9); the new labelled card preview renders too. Proposal: cache the image per card. | `App/Features/Share/ShareCards.swift:214`, `:253` |
| m4 | Tidy, then re-import, can bring back a merged wording (gap 7). | `Packages/RMCCore/Sources/RMCCore/Merge.swift` |
| m5 | Map pills stop growing at xxLarge text (gap 8, a v1 decision). | `App/Features/Map/MapHero.swift:13` |
| m6 | With no device passcode, the Face ID lock toggle can be turned on but locks nothing; Troubleshooting says "Lock: No passcode" (gap 10). | `App/Features/Shared/RootView.swift:202` |
| m8 | Whether a free Personal Team can sign the App Groups capability wasn't confirmed (Apple's capability table didn't load as text). DEVICE-TEST says what to do if Xcode refuses. | `docs/DEVICE-TEST.md` |
| m9 | `rename/whataiknows-publisher` and `fix/first-run-fits-screen` are fully merged but not deleted: this session's proxy refused the branch deletes. Delete them on GitHub › Branches. | GitHub |
| m7 | The local Debug build is unsigned, so its share extension has no App Group and always says "Nothing to save". Not a user bug, but it hid bugs 1 and 2. Build with `CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES` to test sharing in the simulator. | `project.yml` (developer note) |

## Security findings
- **Secrets in git history:** gitleaks 8.30.1 (official release, checksum checked) over the whole history: 3 hits, all the made-up key `AKIA…MNOP` that tests the secret filter. Listed in `.gitleaksignore`. No real secret found. No history was rewritten.
- **Network:** no networking code in the app or the share extension (no URLSession, sockets or web views); a shared link is never opened or fetched. `PrivacyInfo.xcprivacy` declares no tracking and no collected data.
- **Data at rest:** the vault and the pending share use complete file protection; the pending share is excluded from backups and deleted once taken. Not checkable in the simulator; on DEVICE-TEST.
- **Lock:** the app lock can't be bypassed on cold launch, return from background, a notification, or a share; the app-switcher cover shows above sheets (`ShieldTests`).
- **Logs and notifications** contain no fact text. Debug-only code (`DemoData`, `PasteFixtures`) isn't in Release (`check-binary.sh`, 41 checks).
- **Entitlements:** only the App Group, for the app and the extension.
- **Workflows:** actions pinned to commit SHAs; `site.yml` grants nothing by default, deploys only from `claude/ios-v1-x5yw7z`; checkouts don't keep the token.
- **Website:** CSP meta tag on every page, no third-party scripts, fonts or trackers.

## Performance
- **Huge input:** a realistic huge reply (2,000 facts) imports in 0.2 s in Release. A hostile paste of 50,000 nested brackets stalls the screen for about 1 s (m1). The fuzz test takes 3.2 s alone; it once took 11.1 s while the Mac was under a load average of 44, which is why its limit stays at 8 s.
- **Leaks: none.** `leaks` on the Release simulator app (iPhone 18 Pro, sample person on the map, 07:34): "0 leaks for 0 total leaked bytes", physical footprint 10.3 MB.
- **Launch time: only a rough number.** Instruments' App Launch trace stalled this 8 GB Mac from about 03:55 to 06:25, so I stopped it. Timing `simctl launch` instead gave 60 s, 25 s and 9.6 s for three launches, but the Mac's load average was 21 to 26 then, and that time includes the simctl tool itself, so it says nothing about the app. Measure it on the phone: `docs/DEVICE-TEST.md` step 18 (Xcode Profile › App Launch, then Organizer › Launches after TestFlight).

## Phase 4 walkthrough notes
- **Home-screen name:** "What AI Knows" fits under the icon without being cut off (iPhone 18 Pro). No shorter name needed. `docs/audit-screens/home-screen.png`.
- **Share extension (signed simulator build):** a Safari link says "That's a link" and saves nothing; selected Safari text is saved and opens in Add an AI. The share sheet lists the extension as "What AI Knows". Notes isn't installed on the simulator, so sharing from Notes is on DEVICE-TEST.
- **Corrupt vault and older data:** covered by tests (`DamagedVaultTests`: garbage, half-written and empty files start fresh, say so, and keep the old file; older data reads unchanged: `Stage1Tests.testOldGradesStillRead` and `testOldImportsReadAsAsked`).
- **Smallest iPhone (17e) and largest (18 Pro Max):** every screen opened from the debug menu, at default and AX XXXL text. Apart from the grade card at AX XXXL (bug 3), nothing was cut off or overlapping. The `small-*` and `large-*` screenshots are below.
- Not walked by hand tonight (covered by UI tests or on DEVICE-TEST): every realworld fixture paste (covered by `RealWorldTests.testCorpus`), Face ID match/no match, the mailto fallback, notifications allowed/denied.

## Screenshots (`docs/audit-screens/`)
- `small-*.png` (iPhone 17e, 24) and `large-*.png` (iPhone 18 Pro Max, 24): every screen, with `-large-text` at AX XXXL.
- `fixed-grade-large-text.png`: the grade card after bug 3's fix.
- `share-safari-link.png` ("That's a link"), `share-safari-text.png` ("Saved") and `share-safari-text-in-app.png` (the text lands in Add an AI).
- `home-screen.png`: the name under the icon.
- `site-home.png`, `site-help.png`, `site-privacy.png`: the website (taken in Phase 0, before its phone images were remade).
- App Store set: `docs/app-store-screenshots/01-map.png` … `08-your-data.png`. The site's three phone images (`site/assets/screens/`) were remade from them tonight: the old ones still said "RememberMeChat".

## Proposals (not done: bigger than tonight's rules allow)
1. ~~Parse imports off the main thread (m1).~~ Done Dec 9 (2g).
2. Cache rendered share cards (m3).
3. ~~Give Iowa, Utah and any other differing state their own entries (M1).~~ Iowa and Utah done Dec 9 (2j); other states wait for the lawyer.
4. Add a one-line developer note or a `make sim-signed` script for testing the share extension locally (m7).

## Your to-do list
1. **DNS:** add the records in Cloudflare for whataiknows.app (`docs/CUSTOM-DOMAIN.md`), then tick Enforce HTTPS.
2. **Enroll** Jobson Consulting Services LLC as an organization (D-U-N-S first).
3. **Register** `app.whataiknows`, `app.whataiknows.share` and `group.app.whataiknows`; create the app record.
4. **Add the 4 secrets** (ASC key ID, issuer ID, .p8, team ID).
5. ~~**Merge** `audit/overnight` into `claude/ios-v1-x5yw7z`.~~ Done Dec 9, with `fix/trust`. Before TestFlight, you can install a Debug build with a free Personal Team (top of `docs/DEVICE-TEST.md`).
6. **TestFlight**, then `docs/DEVICE-TEST.md` (include sharing from Notes and from each AI app) and `docs/REAL-AI-TEST.md`.
7. **Lawyer:** `docs/AUDIT-LAWYER-LIST.md` (9 items; 2-4 updated Dec 9 for Iowa, Utah and New Jersey) and the request letters.
7a. **Source check:** run it from the Actions tab and close issue #4 when nothing is broken (M4).
8. **Listing:** paste fields, add the screenshots, answer the questionnaires, submit (`docs/LAUNCH-CHECKLIST.md` steps 13-16).

