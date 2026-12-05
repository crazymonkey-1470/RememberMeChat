# App Store listing

## Basics
- **Name:** RememberMeChat
- **Subtitle:** See what your AIs know about you
- **Category:** Utilities
- **Price:** Free
- **Bundle ID:** set `BUNDLE_ID` in `project.yml` (currently the placeholder `com.example.remembermechat`).

## Promotional text (170 characters max)
See what your AI assistants remember about you, all in one map. Grade it, ask them to forget, and draft privacy requests. Your data stays on your iPhone.

## Description
What do your AIs remember about you?

RememberMeChat gives you one prompt to paste into the AI assistants you use. Each one replies with what it says it remembers about you, and the app turns those replies into one map, showing which AI knows what.

See it
- One mind map of everything your AIs report, grouped by topic.
- Filter by AI to see what each one knows.

Check it
- Swipe through each fact: that's me, or not me.
- See which AI knows you best, and share your results card.

Fix it
- Ask an AI to forget wrong or unwanted facts, with a ready-to-paste request and a cleanup checklist.
- Import again later to see whether it still reports them.

Use your rights
- Draft privacy requests to the companies behind your AIs: see your data, delete it, or stop training on it.
- The right email or form for each company, with deadlines for where you live, reminders, appeals and complaint summaries.
- Plain-language, dated summaries of what each company keeps, with links to its own pages.

Private by design
- No account. No servers. No analytics. The app has no internet code, so it can't send your data anywhere on its own.
- Everything stays on your iPhone. Back it up to a file whenever you like.

RememberMeChat shows what each AI reports when asked. That isn't everything a company holds; its own export or a privacy request shows the rest. This isn't legal advice.

RememberMeChat isn't affiliated with or endorsed by OpenAI, Anthropic, Google, SpaceXSI (formerly xAI) or Microsoft. Product names are used only to say which assistant a fact came from.

## Keywords (100 characters max)
ai,memory,privacy,chatbot,assistant,data rights,gdpr,ccpa,forget,delete,profile,transparency

## App Privacy
**Data Not Collected.** The app collects no data, has no network code and uses no third-party SDKs. `PrivacyInfo.xcprivacy` declares no tracking, no tracking domains, no collected data types and no required-reason APIs.

## Age rating questionnaire notes
- No violence, sexual content, profanity, drugs, gambling, horror or mature themes.
- No unrestricted web access (links open in Safari; there's no in-app browser).
- No user-generated content shared with others, no chat, no contests.
- Expected rating: 4+.

## Review notes
No account needed. The app makes no network requests. It drafts emails the user sends from their own mail app. Try 'Try a sample person' on the first screen.

## URLs
- **Support URL:** https://github.com/crazymonkey-1470/RememberMeChat/issues
- **Privacy policy URL:** https://github.com/crazymonkey-1470/RememberMeChat/blob/HEAD/docs/PRIVACY-POLICY.md (`HEAD` always means the default branch)
- **Marketing URL:** optional; the repo's README works.

## Screenshots
App Store Connect needs 6.9-inch iPhone screenshots (1320×2868). They're ready in [`docs/app-store-screenshots/`](app-store-screenshots/), in upload order, with a caption above each screen. Upload all of them to the 6.9-inch slot; App Store Connect scales them for smaller iPhones.

How they're made, if the screens change:
1. CI takes the raw set on an iPhone Pro Max simulator on every run (`ci-results` branch, `latest/appstore/`).
2. `python3 scripts/make-appstore-shots.py <raw-dir> docs/app-store-screenshots` adds the captions (needs Pillow). Captions are in that script.

Screenshots use the made-up sample person, never real data. Product names appear in plain text only, never as logos.

## Release steps (the shortest path)
1. **Apple Developer Program:** enroll at developer.apple.com (yearly fee; approval can take a day or two).
2. **Bundle ID:** pick one you own, like `com.yourname.remembermechat`, and set `BUNDLE_ID` in `project.yml`. It can't change after the first upload.
3. **App Store Connect:** My Apps › + › New App: iOS, name "RememberMeChat" (if it's taken, try "RememberMe for AI"), the bundle ID from step 2, SKU `remembermechat`.
4. **API key:** Users and Access › Integrations › App Store Connect API › Team Keys › +, Admin access. Download the `.p8` once.
5. **GitHub secrets** (repo Settings › Secrets and variables › Actions): `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (the whole `.p8` text) and `APPLE_TEAM_ID` (Membership details on developer.apple.com).
6. **Upload:** Actions › iOS › Run workflow › tick "testflight". CI already proves the Release build compiles; this step signs and uploads it. The build shows in TestFlight after Apple processes it (often 10–30 minutes).
7. **Try it on your iPhone** with the TestFlight app: import a real reply from each AI you use, Face ID lock, Send email and reminders.
8. **Listing:** paste the text above into App Store Connect; App Privacy › "Data Not Collected"; age rating answers above; upload the screenshots; privacy policy and support URLs above.
9. **Submit for review**, with the review notes above. Review usually takes a day or two.
