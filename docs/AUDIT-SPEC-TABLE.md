# Spec table (overnight audit, Phase 1)

Checked 2026-12-06 against `docs/OVERNIGHT-PROMPT.md` (v1), `docs/PHASE2-PROMPT.md`, `docs/DECISIONS.md` (Stage 1, rename) and the gaps in `docs/AUDIT.md`. "Proof" is the test that would fail if the requirement broke. **Gap** marks the rows that went on the fix list (bottom of this file).

## v1 scope (OVERNIGHT-PROMPT §2, §7, §8)
| # | Requirement | Built in | Proof |
|---|---|---|---|
| 1 | First run: net, "What do your AIs know about you?", "Add your first AI", "Try a sample person", "Restore from a backup" | `App/Features/Map/MapScreen.swift` | UI `testResetShowsFirstRun`, `ReleaseBehaviorTests.testLaunchArgumentsAreIgnored`, audit `testFirstRun` |
| 2 | Sample person, kept apart from real data | `App/Debug/DemoData.swift`, `RMCCore/Profile.swift` (SamplePerson), separate `sample.json` | `testSample`, `testSamplePersonMatchesFixtures`, `testSampleNeverMixesWithRealData`, UI `testSamplePersonAndClaudeFilter` |
| 3 | Add an AI: copy master prompt, open AI with prompt, paste reply | `App/Features/Add/AddAIScreen.swift`, `RMCCore/Prompts.swift` | `testPromptsMatchBrief`, `testMasterPromptRoundTrip`, `testChatGPTAndClaudeCarryTheWholePrompt`, UI `testAddOffersToOpenTheAIWithThePrompt` |
| 4 | Lenient parsing, repairs, fences, chatter, plain lists, refusals, templates | `RMCCore/Parse.swift`, `Normalize.swift` | `ParseTests` (27 tests), `RealWorldTests.testCorpus` (50 cases), `testFuzz`, `testHugeReplyIsFast` |
| 5 | Secret filter, and secrets not kept in the raw reply | `RMCCore/Cleanup.swift` (`redactSecrets`) | `testSecretFilter`, `testAllSecretsIsZeroFacts`, `testSkippedSecretsArentKeptInTheRawReply` |
| 6 | Multi-part replies | `RMCCore/Vault.swift` (`apply`) | `testMultiPartImport`, `testSeveralBlocksJoinAndLastDecidesCompleteness` |
| 7 | Review before adding (checkboxes, category chip, banners) | `App/Features/Add/ReviewSheet.swift` | `ReviewTextTests` (4), UI `testReviewBeforeAdding`, `testPlainListReviewShowsTheBanner` |
| 8 | Re-import replaces, keeps grades, "Kept by you" | `Vault.swift` | `testReimportKeepsGradesAndKeptByYou`, `testReimportRemovesUngradedOrphansAndKeepsEdited` |
| 9 | AI mismatch note | `Vault.swift`, `ReviewSheet.swift` | `testAIMismatch`, `testTheReplyPicksTheAIItNames` |
| 10 | Map: categories around You, dots by AI, filter, summary lines | `App/Features/Map/*`, `RMCCore/MapGeometry.swift`, `Mapping.swift` | `testSixAngles`, `testFactPlacement`, `testDotClusters`, `testSampleHasNoOverlaps`, `testEightCategoriesBySixteenFactsStayInside`, `testMapGroupsCapAtEight` |
| 11 | Fact detail: edit, move, delete with 6 s undo, sources, four answers | `App/Features/Facts/FactDetailSheet.swift` | `testEditAndMove`, `testDeleteAndUndo`, `testFourAnswers` |
| 12 | Grade: swipes, Right/Wrong, Out of date, Never told, sensitive first | `App/Features/Grade/GradeScreen.swift`, `RMCCore/Score.swift` | `testGradeDeckOrder`, `testSensitiveFactsComeFirst`, `testGradingScenario`, UI `testGradeSwipesAndUndo` |
| 13 | Three numbers (knows, wrong, not in settings) and "Check its settings" | `RMCCore/Results.swift`, `App/Features/Add/SettingsCheckSheet.swift` | `Stage1Tests` (`testSettingsPasteCountsWhatIsntShown`, `testSecondSettingsPasteReplacesTheFirst`, `testSettingsPasteDoesntChangeForgetStatus`, `testMatching`) |
| 14 | Reveal screen after import | `App/Features/Share/RevealSheet.swift` | UI smoke (`revealCount`) in `testReviewBeforeAdding` |
| 15 | Results card: numbers only; wrong guess only if picked; never a true fact | `RMCCore/ResultsCard.swift`, `App/Features/Share/ShareCards.swift` | `testCardNeverHasFactTextByDefault`, `testResultsCardIsNumbersOnlyUnlessAWrongGuessIsPicked`, `testResultsCardUpToFiveAIs`, `testCardWordsForOneAI` |
| 16 | "N things I don't remember telling it" line | `ResultsCard.words(for:)` | `testCardWordsForOneAI` |
| 17 | Copy my profile (exact format, toggles) | `RMCCore/Profile.swift`, `App/Features/Profile/ProfileSheet.swift` | `testSampleProfile`, `testToggles`, `testTrailingPeriodStrippedAndRejectedLeftOut` |
| 18 | Your data: backup/restore, Markdown export, delete everything, settings | `RMCCore/Backup.swift`, `App/Features/Data/YourDataSheet.swift` | `testRoundTrip`, `testRejects`, `testMarkdownLeavesOutRejectedAndDeleted`, `testBackupDeleteRestoreIsIdentical`, `testDeleteEverythingDropsAPendingShare`, UI `testYourDataSaysNoInternetCode` |
| 19 | Include in iPhone backups | `App/Persistence/VaultStore.swift` | `testBackupFlagFollowsTheSetting` |
| 20 | Complete file protection | `App/Persistence/VaultStore.swift` (`FileVaultStore.save`) | `testFileHasCompleteProtection` |
| 21 | Corrupt vault: "started fresh", old file kept | `App/AppModel.swift:118`, `FileVaultStore.quarantine` | **Gap A: no test** |
| 22 | Make an AI forget: prompt, checklist, statuses only on complete imports | `App/Features/Forget/ForgetSheet.swift`, `Vault.updateForgetStatuses` | `testForgetPrompt`, `testIncompleteImportNeverChangesStatus`, `testNotReportedAfterForgetAndRemoved`, `testChecklistTicksPersist` |
| 23 | Forget wording: Asked / No longer reported / Still reported, never "Forgotten" | `Vault.swift`, `ForgetSheet.swift` | `testStatus`; wording check in Phase 10 grep |
| 24 | Privacy requests: compose, route, mailto encoded, deadlines, appeal, complain | `RMCCore/Requests.swift`, `App/Features/Requests/*` | `RequestsTests` (18), `testMailtoEncoding`, `testEverySpecialCharacterIsEncoded`, UI `testPrivacyRequestReachesPreview` |
| 25 | Deadlines across time zones and DST | `Deadlines.due` (`Requests.swift:146`) | **Gap B: only UTC is tested** |
| 26 | Reminders: permission only when asked, cancelled on delete | `App/Features/Shared/SystemServices.swift` | `testReminderPermission`; delete path read in code only (simulator can't schedule reliably) |
| 27 | AI privacy facts, Know your rights, "This isn't legal advice" | `App/Features/Privacy/PrivacyScreen.swift`, `services.json`, `jurisdictions.json` | `testServicesFile`, `testJurisdictionsFile`, `testEveryJurisdiction`, UI audit `testPrivacy` |
| 28 | Transparency report: counts only | `RMCCore/TransparencyReport.swift` | `testCountsOnlyAndNoFactText` |
| 29 | Nudges: back up, still reported, overdue | `RMCCore/Nudges.swift` | `testStillReportedTriggersNudge` (backup and overdue read in code) |
| 30 | Tidy duplicates (merge, undo) | `RMCCore/Merge.swift`, `App/Features/Data/TidyDuplicates.swift` | `MergeTests` (5) |
| 31 | The Profile tab (first called You; profile, timeline, privacy, settings…) appears with the first map (was: Privacy tab after grading or a request; Dec 10 2026) | `AppModel.showsYouTab`, `RootView.swift` | UI smoke (`testSharedReplyOpensReview`, `testReviewBeforeAdding`) |
| 32 | Old vaults still load (grades, import origin) | `Models.swift` `decodeIfPresent` | `testOldGradesStillRead`, `testOldImportsReadAsAsked` |

## Phase 2 (PHASE2-PROMPT)
| # | Requirement | Built in | Proof |
|---|---|---|---|
| 33 | App switcher cover and lock above sheets | `App/Features/Shared/RootView.swift` (Shield) | `ShieldTests.testCoverAndLockShowAboveSheets` |
| 34 | Encryption line and Troubleshooting section | `App/Features/Data/Troubleshooting.swift` | `TroubleshootingTests` (4) |
| 35 | Launch arguments ignored in Release | `App/LaunchOptions.swift` | `ReleaseBehaviorTests` (Release run in ci.sh), `check-binary.sh` |
| 36 | No networking in binary; Info.plist; privacy manifest; icon alpha | `scripts/check-binary.sh` | run in Phase 2 |
| 37 | Accessibility audit on six screens; contrast | `AppUITests/ReleaseAndAuditUITests.swift`, `ContrastTests` | the tests themselves; **Gap C: the reveal, settings-check and share-card sheets (Stage 1) aren't audited** |
| 38 | TestFlight preflight | `scripts/testflight-preflight.sh` | `scripts/tests/test-preflight.sh` |
| 39 | Transparency site, no JS, link check | `scripts/build-site.py` | `scripts/tests/test-site-check.py`, `--check` |
| 40 | Source watchdog | `scripts/check-sources.py`, `facts-check.yml` | `scripts/tests/test-check-sources.py` |
| 41 | Share extension: text and links, taken once | `ShareExtension/ShareViewController.swift`, `RMCCore/PendingShare.swift` | `PendingShareTests` (`testOnlyALink`, `testTakeReturnsTheShareOnce`, `testEmptyAndHugeSharesAreRefused`), `ShareTests`, UI `testSharedReplyOpensReview` |

## Names and store (tonight's prompts)
| # | Requirement | Built in | Proof |
|---|---|---|---|
| 42 | "What AI Knows" everywhere a person sees it | Info.plist display names, app strings, store text, site | `check-binary.sh` (display name), `check-metadata.py`; Phase 8 grep |
| 43 | Bundle IDs `app.whataiknows`, `.share`, `group.app.whataiknows` | `project.yml` `BUNDLE_ID`, entitlements | `check-binary.sh`; Phase 8 |
| 44 | Publisher, support email, URLs in About | `YourDataSheet.swift` `AppInfo` | `testAboutLinksAndDisclaimer` |
| 45 | Not affiliated line (5.2.1) | About (`AppInfo.notAffiliated`), review notes | `testAboutLinksAndDisclaimer`; the site footer on every page says it |
| 46 | Website pages, 404, icons, OG/Twitter, robots, sitemap, no JS | `scripts/build-site.py`, `site/` | `--check` (also requires the CSP meta tag on every page), site tests |

## AUDIT.md gaps, re-checked
| # | Gap | Status tonight |
|---|---|---|
| 1, 2, 11 | Shield under sheets; raw reply kept secrets; no restore on first screen | Still fixed; their tests pass (`testCoverAndLockShowAboveSheets`, `testSkippedSecretsArentKeptInTheRawReply`; "Restore from a backup" on the first screen) |
| 3, 4 | Release behavior and accessibility checked by reading only | Closed by P3 (`ReleaseBehaviorTests`, the audit tests); re-run in Phases 2 and 7 |
| 5 | File protection, Face ID, Mail, notifications can't be checked on Simulator | Still open: needs `DEVICE-TEST.md` on a phone (Andrew's to-do) |
| 6 | Real AI replies never imported | Still open: `REAL-AI-TEST.md` (Andrew's to-do) |
| 7 | Tidy, then re-import, can bring back a merged wording | Still open (Low, known) |
| 8 | Map pills stop growing at xxLarge | Still open (Low, v1 decision) |
| 9 | Share buttons render their PNG on every redraw | Still open (Low): proposal in the report |
| 10 | No passcode: Face ID lock toggle can be turned on but locks nothing | Still open (Low): Troubleshooting shows "Lock: No passcode" |

## Fix list from Phase 1
- **A.** Test the corrupt-vault recovery: "started fresh" message and the old file kept (Phase 3).
- **B.** Test deadlines in a non-UTC time zone across a DST change, and non-US date text (Phase 3/5).
- **C.** Run the accessibility audit on the reveal, settings-check and share-card sheets (Phase 7).
- ~~D.~~ Withdrawn: the site footer already says "Not affiliated with or endorsed by any AI company" on every page.
- ~~E.~~ Withdrawn: every page already has the CSP meta tag, and `--check` requires it.
