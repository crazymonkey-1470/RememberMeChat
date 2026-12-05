# Launch checklist: from today to "Ready for Review"

Do these in order. Each step says where to tap.

1. **Merge the launch-fixes pull request** once its CI check is green. github.com/crazymonkey-1470/RememberMeChat › **Pull requests** › "Launch fixes…" › **Merge**. (Phase 2 and the share extension are already merged.) The TestFlight lane, the site and the source check all run from the default branch.
2. **Enroll in the Apple Developer Program.** developer.apple.com/programs › **Enroll** (or the Apple Developer app › Account › Enroll Now). Individual: your Apple Account with two-factor authentication, yearly fee. Organization instead: you need a D-U-N-S number, a work email and a website on the company's domain. Approval can take a day or two.
3. **Register the bundle ID.** developer.apple.com/account › **Certificates, IDs & Profiles** › **Identifiers** › **+** › App IDs › App › Description "RememberMeChat", Bundle ID **Explicit** `com.andrewjobson.remembermechat` › tick **App Groups** › Continue › Register. Then the share extension: **+** › App IDs › App › Description "RememberMe Share", Bundle ID **Explicit** `com.andrewjobson.remembermechat.share` › tick **App Groups** › Register. Then **+** › **App Groups** › Description "RememberMe", ID `group.com.andrewjobson.remembermechat` › Register. Open each of the two App IDs › App Groups › **Configure** › tick the group › Save. (Why: [design/share-extension.md](design/share-extension.md).)
4. **Create the app record.** appstoreconnect.apple.com › **Apps** › **+** › **New App**: Platform iOS, Name "RememberMeChat" (if it's taken: "RememberMeChat: AI Memory"), Primary language English (U.S.), Bundle ID from step 3, SKU `remembermechat`, User access Full › Create.
5. **Create a Team API key.** App Store Connect › **Users and Access** › **Integrations** › **App Store Connect API** › **Team Keys** › **Generate API Key** (or **+**): name "GitHub", Access **Admin** › Generate. Download the `.p8` (only once). Note the **Key ID** (in the table) and the **Issuer ID** (above the table).
6. **Add the four repository secrets.** github.com/crazymonkey-1470/RememberMeChat › **Settings** › **Secrets and variables** › **Actions** › **New repository secret**, four times (on a phone, use the browser's desktop site):
   - `ASC_KEY_ID`: the Key ID;
   - `ASC_ISSUER_ID`: the Issuer ID;
   - `ASC_KEY_P8`: the whole `.p8` file, including the BEGIN and END lines;
   - `APPLE_TEAM_ID`: developer.apple.com/account › **Membership details** › Team ID.
7. **Get a TestFlight build.** GitHub › **Actions** › **iOS** › **Run workflow** › branch `claude/ios-v1-x5yw7z` › tick **testflight** › Run workflow. When it's green, `ci-results` › `latest/testflight.md` ends with "TestFlight: uploaded build N". Then App Store Connect › Apps › RememberMeChat › **TestFlight** › **Internal Testing** › **+** › add yourself, and install from the TestFlight app. If it failed, the end of `testflight.md` says why; send it to Claude Code.
8. **Run the device test:** [DEVICE-TEST.md](DEVICE-TEST.md).
9. **Run the real-AI test:** [REAL-AI-TEST.md](REAL-AI-TEST.md), then send Claude Code the message at its end so it fixes what breaks.
10. **Review the facts.** Work through [FACTS-REVIEW.md](FACTS-REVIEW.md): each company fact and deadline against its source link.
11. **Have a lawyer glance at the request letters** (access, deletion, training opt-out, appeal and complaint summary; v1 10.4 and 10.5). The text is in `Packages/RMCCore/Sources/RMCCore/Requests.swift` and shows in the app under Privacy › an AI › Start a request › Preview.
12. **Put the site live** (the listing's privacy and support links point to it). github.com/crazymonkey-1470/RememberMeChat › **Settings** › **Pages** › Source: **GitHub Actions**. Then **Actions** › **Site** › **Run workflow**. When it's green, check https://crazymonkey-1470.github.io/RememberMeChat/privacy/ opens.
13. **Paste the listing.** App Store Connect › Apps › RememberMeChat › **iOS App 1.0** (Prepare for Submission): paste each field from [docs/app-store/](app-store/) (see the table in [APP-STORE.md](APP-STORE.md)). **App Information**: category Utilities, secondary Productivity. **App Review Information** › Notes: `review_notes.txt`; sign-in required: off. Pick the TestFlight build under **Build**.
14. **Add the screenshots.** On the version page › **iPhone 6.9" Display** › drag in the 8 files from [`docs/app-store-screenshots/`](app-store-screenshots/), in their numbered order (on GitHub: open each file › **Download raw file**). They're the CI's 6.9-inch shots with a caption above each. To retake them after a change, push a commit with `[appstore]` in its message (or ask Claude Code), then run `scripts/make-appstore-shots.py` on `latest/screenshots-6.9/` from the `ci-results` branch.
15. **Answer the questionnaires.**
   - **App Privacy** (left sidebar) › Get Started › "No, we do not collect data from this app" › Publish. Privacy Policy URL: `privacy_url.txt`.
   - **Age Rating** (App Information › Age Rating › Edit): answers in `age_rating.md`.
   - **Export compliance:** nothing to answer; the build already says it uses no non-exempt encryption (`export_compliance.md`).
16. **Submit.** Version page › **Add for Review** › **Submit to App Review**. Review usually takes a day or two.
17. **After approval,** add the App Store link to the site's home page: tell Claude Code the link, or add it to `site/index.md` yourself.
