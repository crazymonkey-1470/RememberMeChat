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
CI saves screenshots on the `ci-results` branch under `latest/screenshots/`. Suggested set, in order:
1. `02-map.png`: the map with the sample person.
2. `06-grade.png`: grading.
3. `07-card.png`: the results card.
4. `10-forget.png`: making an AI forget.
5. `13-request-compose.png`: a privacy request.
6. `12-facts-chatgpt.png`: what one AI keeps.

CI runs on a standard 6.1–6.3 inch iPhone simulator. App Store Connect needs 6.9-inch screenshots (1320×2868), so run `scripts/screenshots.sh` once on an iPhone Pro Max simulator, for example:

```sh
xcodegen generate
xcodebuild build -project RememberMeChat.xcodeproj -scheme RememberMeChat \
  -destination "platform=iOS Simulator,name=iPhone 17 Pro Max" -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO
xcrun simctl list devices available | grep "Pro Max"     # copy the device's UDID
scripts/screenshots.sh <UDID> build/appstore-screenshots
```

Screenshots use the made-up sample person, never real data. Product names appear in plain text only, never as logos.
