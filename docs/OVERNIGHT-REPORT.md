# Overnight report: RememberMeChat for iPhone v1

- **Started:** Sat Dec 5 06:12:20 UTC 2026
- **Ended:** Sat Dec 5 07:50 UTC 2026 for v1 (definition of done met; Andrew then waived the pull request and `main`). Ship prep followed in the afternoon (see below).
- **Hours worked:** about 1.7 overnight, plus ship prep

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

## Ship prep (afternoon, after Andrew asked to get it out as soon as possible)
- **Release build in CI:** every run now compiles the Release configuration for a device (unsigned), which is what TestFlight archives. Before this it had never been built.
- **App Store screenshots:** CI takes the set on a 6.9-inch Pro Max simulator (`latest/appstore/` on `ci-results`); captioned versions ready to upload are in [`docs/app-store-screenshots/`](app-store-screenshots/).
- **Release steps:** the shortest path from here to the App Store is in [`docs/APP-STORE.md`](APP-STORE.md#release-steps-the-shortest-path).
- **Fixes:** the privacy policy link pointed at a `main` branch that doesn't exist (now `blob/HEAD`); About and the App Store description say the app isn't affiliated with the AI companies; share cards center their content instead of leaving the bottom half empty.
- **Messier pastes:** the reply parser now copes with comments, non-breaking and zero-width characters and raw line breaks that chat apps leave in copied text (6 new core tests, 98 in all).

## Andrew's checklist
1. Follow the release steps in `docs/APP-STORE.md` (developer account, bundle ID, App Store Connect record, API key, secrets, TestFlight run, listing, submit).
2. Run the master prompt in ChatGPT, Claude, Gemini, Grok and Copilot on personal accounts, and paste each reply into the app. Real replies go only in the gitignored `fixtures/real/`; never commit them.
3. (Done in phase 2: `LICENSE` names Andrew Jobson and the bundle ID is set.) The repo URL is set to this repo in `AppInfo` (App/Features/Data/YourDataSheet.swift), `docs/PRIVACY-POLICY.md` and `docs/APP-STORE.md`; change it there if the public repo moves.
4. Re-check the dated facts in `services.json` before launch.
5. Have a lawyer glance at the request templates (10.4 and 10.5).

## Decisions and blockers
- Decisions: [docs/DECISIONS.md](DECISIONS.md)
- Blockers: [docs/BLOCKERS.md](BLOCKERS.md)

## Known issues and next steps
1. No pull request and no `main`, by Andrew's choice; `claude/ios-v1-x5yw7z` is the default branch (see `docs/BLOCKERS.md`).
2. Complete file protection is checked on a device only; the simulator reports no protection class (the test checks the write options there).
3. Face ID lock, mail compose and reminders need a real iPhone to try; the simulator has no mail account or biometrics.
4. Only made-up sample data has been imported; real replies from each AI are untested (morning checklist step 2).
5. The TestFlight upload (`scripts/testflight.sh`) hasn't run yet: it needs Andrew's developer account and secrets. CI proves the Release build compiles, but signing is only tested by that first upload.
6. After "Tidy up duplicates", re-importing an AI can bring back a merged-away wording as a separate fact; run Tidy up duplicates again.
7. Map pills stop growing at Dynamic Type xxLarge so the 390×350 map stays readable; at accessibility sizes the whole Map scrolls.
8. Next: run TestFlight, try every flow on a device, and re-check `services.json` and `jurisdictions.json` before launch.
