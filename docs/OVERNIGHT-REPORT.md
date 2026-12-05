# Overnight report: RememberMeChat for iPhone v1

- **Started:** Sat Dec 5 06:12:20 UTC 2026
- **Ended:** (in progress)
- **Hours worked:** (in progress)

## Milestones
- **M0 Bootstrap:** done. CI green end to end on 6896f80 (Xcode 26.6, iPhone 17 Pro, iOS 26.5); results read back from `ci-results`.
- **M1 Core logic:** done. RMCCore complete; 91 tests pass on Linux and on CI.
- **M2 Import and map:** in progress.
- **M3 Grade and share:** in progress.
- **M4 Your data:** in progress.
- **M5 Forget:** in progress.
- **M6 Privacy requests and rights:** in progress.
- **M7 Facts, transparency and ship-readiness:** in progress.
- **M8 (optional):** `scripts/testflight.sh` written; "Tidy up duplicates" done in RMCCore (tested) and in Your data.

## What to look at first
- Screenshots: https://github.com/crazymonkey-1470/RememberMeChat/tree/ci-results/latest/screenshots
- CI report: https://github.com/crazymonkey-1470/RememberMeChat/blob/ci-results/latest/report.md
- Latest run: (filled in at the end)

## Andrew's morning checklist
1. Create `main` (see `docs/BLOCKERS.md`), then review the pull request and merge it.
2. Run the master prompt in ChatGPT, Claude, Gemini, Grok and Copilot on personal accounts, and paste each reply into the app. Real replies go only in the gitignored `fixtures/real/`; never commit them.
3. Change `BUNDLE_ID` in `project.yml` (now `com.example.remembermechat`) and fill in `[COPYRIGHT HOLDER]` in `LICENSE`. The repo URL is already set to this repo in `AppInfo` (App/Features/Data/YourDataSheet.swift), `docs/PRIVACY-POLICY.md` and `docs/APP-STORE.md`; change it there if the public repo moves.
4. For TestFlight:
   1. Join the Apple Developer Program.
   2. Create the app record in App Store Connect with the same bundle ID.
   3. Create a Team API key with Admin access (Users and Access › Integrations › App Store Connect API).
   4. Add the repo secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (the .p8 file's text) and `APPLE_TEAM_ID`.
   5. Run the workflow manually with "testflight" ticked.
   6. Install the TestFlight app on the iPhone.
5. Re-check the dated facts in `services.json` before launch.
6. Have a lawyer glance at the request templates (10.4 and 10.5).

## Decisions and blockers
- Decisions: [docs/DECISIONS.md](DECISIONS.md)
- Blockers: [docs/BLOCKERS.md](BLOCKERS.md)

## Known issues and next steps
(filled in at the end)
