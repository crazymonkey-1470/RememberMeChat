# Overnight report: RememberMeChat for iPhone v1

- **Started:** Sat Dec 5 06:12:20 UTC 2026
- **Ended:** Sat Dec 5 07:50 UTC 2026 (definition of done met except the pull request, which needs a `main` branch; see Blockers)
- **Hours worked:** about 1.7

## Milestones
- **M0 Bootstrap:** done. CI green end to end on `6896f80` (Xcode 26.6, iPhone 17 Pro, iOS 26.5); results read back from `ci-results` with `wait-ci.sh`.
- **M1 Core logic:** done. RMCCore complete; 92 tests pass on Linux (Swift 6.2) and on CI.
- **M2 Import and map:** done. UI smoke steps 1–3 pass; screenshots 01–05 checked (no overlapping pills or dots, readable text, token colors); kill and relaunch keeps the vault (app test).
- **M3 Grade and share:** done. UI step 4 passes; screenshots 06–08 checked; 12.3 scores and the 12.4 profile text match exactly (core tests, and screenshots 07 and 08).
- **M4 Your data:** done. Backup → delete everything → restore gives an identical vault (app test); the backup flag follows "Include in iPhone backups" (app test); app lock uses `LAContext` `.deviceOwnerAuthentication`; screenshot 09 checked.
- **M5 Forget:** done. 12.2 forget rules covered by core tests (statuses update only on complete imports); Forget list and checklist ticks saved; screenshot 10 checked.
- **M6 Privacy requests and rights:** done. UI step 5 passes (preview shows dsar@openai.com); screenshots 11, 13, 14 and 15 checked; the NJ letter in 13 matches 10.4.
- **M7 Facts, transparency and ship-readiness:** done. 8.12 with share card, 8.16, app icon, privacy manifest, `docs/PRIVACY-POLICY.md`, `docs/APP-STORE.md`, README; all 17 screenshots checked, including large text; UI step 6 passes; privacy check passes.
- **M8 (optional):** done except running TestFlight. "Tidy up duplicates" (merge prompt, lenient parse, conflicting grades skipped, merge into the member with most sources, Undo) is in RMCCore with tests and in Your data; `scripts/testflight.sh` is written but not run (it needs Andrew's App Store Connect secrets).

## What to look at first
- Screenshots: https://github.com/crazymonkey-1470/RememberMeChat/tree/ci-results/latest/screenshots
- CI report: https://github.com/crazymonkey-1470/RememberMeChat/blob/ci-results/latest/report.md
- Latest green run: https://github.com/crazymonkey-1470/RememberMeChat/actions (commit on `claude/ios-v1-x5yw7z`; the report's commit line names it)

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
1. No pull request yet: the repo has no `main` branch, and this session isn't allowed to push one. Create `main` from `99879ab`, then open the PR from `claude/ios-v1-x5yw7z` (see `docs/BLOCKERS.md`).
2. Complete file protection is checked on a device only; the simulator reports no protection class (the test checks the write options there).
3. Face ID lock, mail compose and reminders need a real iPhone to try; the simulator has no mail account or biometrics.
4. Only made-up sample data has been imported; real replies from each AI are untested (morning checklist step 2).
5. CI screenshots are from an iPhone 17 Pro; App Store Connect needs a 6.9-inch run (see `docs/APP-STORE.md`).
6. After "Tidy up duplicates", re-importing an AI can bring back a merged-away wording as a separate fact; run Tidy up duplicates again.
7. Map pills stop growing at Dynamic Type xxLarge so the 390×350 map stays readable; at accessibility sizes the whole Map scrolls.
8. Next: run TestFlight, try every flow on a device, and re-check `services.json` and `jurisdictions.json` before launch.
