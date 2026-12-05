# Audit (Phase 2, P0)

A fresh-eyes check of the code against v1 sections 4.3, 5, 7 and 8, done 2026-12-05. Severity is high (a privacy or safety promise is broken), medium (a promise is unverified or partly kept) or low (polish).

## Checks the brief asked for
| Check | Result | Where |
|---|---|---|
| Forget statuses change only on complete imports | OK | `Vault.apply` calls `updateForgetStatuses` only when `reply.complete`; core tests cover incomplete parts |
| Request letters only include facts with a source from that AI | OK | `RequestText.reportableFacts` filters by `vault.facts(reportedBy:)` (plus that AI's forget asks); the compose sheet offers the same list |
| Results card holds only rejected facts; transparency report never holds fact text | OK | `ResultsCardData.make(from:)` takes a vault and picks from `wrongGuesses()`; `TransparencyReportData` has counts and company lines only |
| Profile and requests copy with `.localOnly` and a 5-minute expiry | OK | `Clipboard.copy(_:sensitive: true)` for profile, forget prompt, merge prompt, request, appeal and complaint summary; only the master prompt copies normally |
| App switcher cover shows whenever the scene isn't active | **Was broken (high), fixed** | The cover sat in the main view, under any open sheet, so a sheet full of facts showed in the app switcher. Now in its own window above everything (`Shield`); test `ShieldTests` |
| App lock asks again every time the app returns from the background | **Was broken (high), fixed** | It asked, but an open sheet stayed on top of the lock screen and usable. The lock now shares the `Shield` window and takes key |
| "Include in iPhone backups" sets `isExcludedFromBackup` | OK | `FileVaultStore.save`; test `testBackupFlagFollowsTheSetting` |
| "Delete everything" cancels pending notifications | OK | `AppModel.deleteEverything` calls `Reminders.cancelAll()` |
| Notification permission only when the person asks for a reminder | OK | Only `Reminders.schedule` asks, and it runs only from "Remind me in 3 days" and "Remind me when it's due" |
| Launch arguments have no effect in Release | OK in code, unverified at run time | `LaunchOptions.current` parses arguments only under `#if DEBUG`; P3 adds a Release UI test |
| Sample data never mixes with real data | OK | Separate `sample.json` store; test `testSampleNeverMixesWithRealData` |

## Gaps found
| # | Severity | Gap | Status |
|---|---|---|---|
| 1 | High | App switcher cover and app lock were under open sheets (see above) | Fixed in P0, with a test |
| 2 | High | The import record kept the whole pasted reply (`rawText`), so a password or account number the import "skipped" was still saved in vault.json and every backup | Fixed in P0: `Cleanup.redactSecrets` replaces every quoted string, then every line, that looks secret with "[removed]" before saving; test `testSkippedSecretsArentKeptInTheRawReply` |
| 3 | Medium | Release-only behavior (launch arguments ignored, no debug screens) is checked by reading code only | P3: `scripts/check-binary.sh` on the Release build, and `ReleaseBehaviorTests` run in Release after uninstalling |
| 4 | Medium | No automated accessibility audit has run; labels were checked by hand | P3: `AccessibilityAuditTests` on six screens, a WCAG contrast test, and large-text screenshots 21–23 |
| 5 | Medium | File protection, Face ID, Mail and notifications can't be checked on the simulator | P1 Troubleshooting section and P8 `DEVICE-TEST.md` |
| 6 | Medium | Real AI replies have never been imported; parsing handles only the fixture shapes and a few repairs | P2: parser v2, a 50-case real-world corpus, fuzzing, and a review screen before every import; `REAL-AI-TEST.md` for real replies |
| 7 | Low | After "Tidy up duplicates", re-importing an AI can bring back a merged-away wording as its own fact | Known (v1 report); run Tidy up duplicates again |
| 8 | Low | Map pills stop growing at Dynamic Type xxLarge; at accessibility sizes the whole Map scrolls instead | Known (v1 decision) |
| 9 | Low | Share buttons render their PNG whenever the sheet redraws (for example on every wrong-guess pick), not when tapped | Later: render on demand |
| 10 | Low | With no device passcode, "Lock with Face ID" can be turned on but can't lock anything (the lock screen lets you straight in) | P1 Troubleshooting shows "Lock: No passcode"; later: disable the toggle with a note |
| 11 | Medium | The first screen had no way to reach Your data, so after "Delete everything", or on a new iPhone, a backup couldn't be restored | Fixed in P8 (found while writing `DEVICE-TEST.md`): "Restore from a backup" on the first screen opens Your data |
