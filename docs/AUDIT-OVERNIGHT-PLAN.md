OVERNIGHT AUDIT: What AI Knows (app + website)
First, save this whole message as docs/AUDIT-OVERNIGHT-PLAN.md, commit and push it, reply "Plan saved", and stop. I'll start the run with /goal.

RULES (all night)
- I'm asleep, so don't wait for me. For reversible calls, decide, log the reason in docs/DECISIONS.md and keep going. Never do anything irreversible: no force-push, no deleting branches or tags, no rewriting history, no license changes, no Apple Developer or App Store Connect actions, no purchases. Log those in docs/BLOCKERS.md for me instead.
- Start `caffeinate -dimsu -t 36000` in the background so the Mac stays awake.
- Work on a new branch, audit/overnight, from the latest claude/ios-v1-x5yw7z. Commit in small steps and push after every phase. Don't merge into claude/ios-v1-x5yw7z (the site deploys from it); I'll approve the merge in the morning.
- The repo is public. Never commit secrets (.p8 files, keys, tokens) or real AI replies, unless they're redacted per REAL-AI-TEST.md.
- This Mac has 8 GB of memory: run one Simulator at a time and shut the rest down.
- Every bug you fix gets a test that fails before the fix and passes after it.
- Final names: the app is "What AI Knows" (with spaces) wherever a person sees it. Domain: https://whataiknows.app. Publisher: Jobson Consulting Services LLC. Support email: support@whataiknows.app. Bundle ID: app.whataiknows, with app.whataiknows.share for the share extension and group.app.whataiknows for the app group. Nothing has been uploaded to Apple yet.
- Keep changes small: fix bugs and finish only what I've already asked for tonight. No rewrites, no new features, and no redesigns beyond my website prompt. Anything bigger goes in the report as a proposal.
- Don't delete any feature, screen or file. If something should go, propose it in the report.
- Only touch files inside the RememberMeChat folder (the Simulator and temporary build files are fine).

PHASE 0: Catch up
- Finish anything left from my earlier prompts tonight: saving everything; the rename, publisher and bundle ID; the share extension handling links; the "N things I don't remember telling it" line; and the website on whataiknows.app with the Matrix/cyberpunk/Tron design. Put all of it on audit/overnight.

PHASE 1: Check the app against its spec
- Treat docs/OVERNIGHT-PROMPT.md, docs/PHASE2-PROMPT.md, docs/DECISIONS.md and the Stage 1 changes as the spec. Make a table: every requirement, where it's built, and which test proves it. Anything missing, broken or untested goes on the fix list. Re-check every gap listed in docs/AUDIT.md.

PHASE 2: Builds and automated checks
- Regenerate the project with XcodeGen. Build Debug and Release for the Simulator, and Release for a generic iOS device with signing turned off. Fix every warning.
- Run xcodebuild analyze and fix the real findings.
- Run every script: ci.sh, check-privacy.sh, check-binary.sh (on the Release build), check-metadata.py, check-sources.py, testflight-preflight.sh, and the tests in scripts/tests.

PHASE 3: Tests
- Run the full core, app and UI test suites. Run the UI suite twice to catch flaky tests, and fix any you find.
- Add a fuzz test for the parser: thousands of random, cut-off, huge, binary, emoji, right-to-left and non-Latin inputs. It must never crash, hang, or take more than a few seconds.
- Fill the test gaps from Phase 1, especially: saving and loading the vault, grading, scores, merging and Tidy duplicates, forget tracking, requests and deadlines, the share card text, and the handoff from the share extension.

PHASE 4: Use every screen like a person would (Simulator, screenshot each one)
- On the smallest and largest iPhone simulators, go through: first run; "Try a sample person"; Add AI for every AI; pasting every file in Packages/RMCCore/Tests/RMCCoreTests/Fixtures/realworld; the reveal screen; grading with all four answers and with swipes; the three numbers; "Check its settings"; the Map; the share card and its caption; the Privacy tab unlocking; Your rights and Learn; writing every type of request (with no Mail account, so the mailto fallback runs); deadlines and reminder notifications (both allowed and denied); Forget; the transparency report; Copy my profile; export; the backup setting; Tidy duplicates; Troubleshooting; the Face ID app lock (enrolled, match, no match, not enrolled); the privacy cover in the app switcher; deleting all data; and relaunching to confirm everything was saved.
- Share extension: share plain text and a link, from both Safari and Notes. Both must work.
- Damaged data: a corrupt or half-written vault file must recover with the "started fresh" message and keep the old file. Data saved by older versions must still load.
- Home screen: take a screenshot and check the app name isn't cut off ("What AI Kno…"). If it is, log it for me with a suggested shorter home-screen name. Don't change the App Store name.

PHASE 5: Edge cases
- The largest Dynamic Type text sizes, VoiceOver labels on every control, Reduce Motion, the smallest screen (nothing clipped or overlapping), very long text, non-Latin text, emoji, fast double taps, killing the app in the middle of a save, a save that fails, time zones and daylight saving changes around request deadlines, and non-US date formats.

PHASE 6: Security and privacy
- Confirm there's no networking anywhere: not in the code, the Release binary's symbols, Info.plist or the entitlements.
- Data stored on the phone: the vault and pending-share files use complete file protection, the backup setting does what it says, and the App Group container is cleaned up after a share is imported.
- The app lock can't be bypassed: on a cold launch, coming back from the background, opening from a notification, or arriving through the share extension.
- Nothing sensitive leaks. No fact text in logs (print, os_log, Logger), in notification text on the lock screen, in the app switcher, or on the share card unless the person turned that on.
- Pasted text is never shown as Markdown or tappable links. Every mailto and other URL is percent-encoded, so a pasted reply can't slip in extra recipients or email headers.
- Debug-only code (DemoData, PasteFixtures, LaunchOptions) isn't in the Release binary.
- Entitlements are the minimum needed. PrivacyInfo.xcprivacy is correct for both the app and the extension, including any required-reason APIs.
- Scan the whole git history for secrets with gitleaks, downloaded from its official GitHub releases page. Put anything found at the top of the report. Don't rewrite history.
- GitHub Actions: least-privilege permissions, no pull_request_target, no untrusted ${{ github.event.* }} values inside run steps, third-party actions pinned to commit SHAs, the TestFlight lane runs only when started by hand, and secrets are never printed.

PHASE 7: Accessibility and performance
- Run XCUIApplication.performAccessibilityAudit() on every screen in the UI tests, and fix what it finds (contrast, labels, 44pt tap targets, Dynamic Type).
- Measure cold launch time. After a full walkthrough, check for memory leaks by running `leaks` against the app's process in the Simulator. Confirm a huge paste doesn't freeze the screen.

PHASE 8: App Store readiness
- Check the app against these App Review Guidelines:
  - 2.1: the sample-person demo works, and the review notes match the app.
  - 2.3: the store text is accurate and within length limits, the screenshots match the current app, and nothing mentions other platforms or prices.
  - 4: design.
  - 5.1.1: no data is collected, so "Data Not Collected" is correct; there are no accounts, so no account deletion is needed; the permission prompts' wording is accurate.
  - 5.1.1(ix): note that Jobson Consulting Services LLC will submit the app.
  - 5.2.1: AI names in plain text only, no logos, and the not-affiliated line is present.
- The 1024px app icon has no transparency. The screenshots meet the 6.9-inch specs, are in order and show the new name (push with "[appstore]" in the commit message so CI retakes them). Check the version and build numbers, the export compliance key, the age rating answers, and the lengths of the name, subtitle, keywords and description.
- "What AI Knows", whataiknows.app, Jobson Consulting Services LLC, the bundle IDs and the app group (in the entitlements and the RMCAppGroup Info.plist key) all match across the app, store text, review notes, privacy policy, support page, site and launch checklist.

PHASE 9: Website (whataiknows.app)
- Every page from my website prompt exists and works: Home, Your rights, Verify, each AI's page, Help, Privacy, a 404 page, a favicon and apple-touch-icon, Open Graph and Twitter tags with a share image, canonical URLs, robots.txt and sitemap.xml.
- No JavaScript, nothing loaded from other sites, self-hosted fonts, and a Content-Security-Policy meta tag (default-src 'self'; script-src 'none').
- The Matrix/cyberpunk/Tron theme is finished. It's easy to read on Privacy, Your rights and Help, turns animation off for Reduce Motion, never flashes more than 3 times a second, meets WCAG AA contrast, and never uses the films' names, logos or characters.
- The privacy policy matches the code line by line. The site names Jobson Consulting Services LLC and shows support@whataiknows.app.
- Build the site, run the site tests, check every link, and validate the HTML with xmllint. Screenshot every page at iPhone width.
- If DNS is live, confirm that https://whataiknows.app loads, www redirects to it, http redirects to https, and the certificate is valid. If DNS isn't live, list exactly what I still need to do.

PHASE 10: Accuracy
- Run the facts check against every source in services.json. List sources that are broken, moved or changed, and fix only what the sources clearly support.
- Check every deadline and rule in jurisdictions.json against its cited official source. Put anything uncertain on a list for my lawyer. Never make up legal facts.
- Every screen follows the honesty rules in section 1.3 of docs/OVERNIGHT-PROMPT.md.

PHASE 11: Fix and re-check
- Fix everything on the list, most serious first. Then run the full test suites, every script and the site build again, and repeat until everything passes. Confirm CI is green on audit/overnight.
- If time is left, do a second, deeper pass on the riskiest parts: the parser, the vault, the app lock, the share extension and requests.

PHASE 12: Report
- Write docs/AUDIT-OVERNIGHT-REPORT.md. Start with a 10-line summary I can read on my phone: go/no-go for TestFlight and for the App Store, the top risks, and what I need to do.
- Then include: what you checked; every bug found and fixed, with its commit; open issues ranked Blocker, Major or Minor, with file and line; security findings; screenshots of the app and website (in docs/audit-screens/); and my to-do list (enroll JCS, get the D-U-N-S number, set up DNS, run the device test and the real-AI test, get the lawyer review, approve the merge).
- Update docs/LAUNCH-CHECKLIST.md to match where things actually stand. Push everything.
