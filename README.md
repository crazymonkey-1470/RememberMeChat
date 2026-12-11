# What AI Knows

**See what your AIs know about you.** An iPhone app that turns what your AI assistants say they remember about you into one map, lets you grade it, helps you ask them to forget, and drafts privacy requests to the companies behind them. Your data stays on your iPhone.

## What it does
1. **See.** Copy one prompt into ChatGPT, Claude, Gemini, Grok, Copilot, Muse or any AI. Paste its reply back. The app shows everything every AI reported in one mind map, with which AI knows what.
2. **Check.** Grade what each AI guessed: Right, Wrong, Out of date, or "Right, but I never told it". What you told it yourself is in its own list. Each AI gets three numbers: how many things it knows, how many are wrong, and how many aren't shown in its own memory settings. Share a numbers-only results card.
3. **Fix.** Ask an AI to forget wrong or unwanted facts: the app copies a ready-made request and a cleanup checklist for that AI's settings. Import again later to see whether it still reports them.
4. **Use your rights.** Draft privacy requests (see my data, delete it, stop training on it, stop stating these facts), routed to each company's email or form, with deadlines for New Jersey, California, other US states, the EU, the UK and elsewhere. Track replies, draft appeals and copy complaint summaries.
5. **Learn.** Dated, sourced, plain-language summaries of what each company keeps, in three layers: the AI's memory, the company's copy of your chats, and trained models.

## Honesty rules
- The app shows what each AI's memory **reports when asked**. That isn't everything the company holds: chat logs, account and usage data stay with the company, and only its own export or a legal request shows those.
- The app never deletes anything from a company. It helps you ask, then checks.
- Forget statuses are "Asked", "No longer reported by {AI}" and "Still reported by {AI}". Never "Forgotten" or "Deleted".
- Company facts are summaries of published pages, shown with the date checked and links to sources. Rights screens say "This isn't legal advice."
- No company logos anywhere. Product names in plain text only.

## Privacy, and how to check it
- No accounts, servers, analytics, crash reporting, ads, tracking or third-party packages. The only dependencies are Apple's frameworks and the local `RMCCore` package.
- `scripts/check-privacy.sh` fails the build if app or core code contains networking APIs, web views, analytics or third-party packages. CI runs it on every push.
- On your iPhone: Settings › Privacy & Security › App Privacy Report shows the app makes no network requests.
- The vault is a JSON file in Application Support, written atomically with complete file protection. "Include in iPhone backups" controls whether device backups include it.
- See [docs/PRIVACY-POLICY.md](docs/PRIVACY-POLICY.md).

## Build on a Mac
Needs Xcode 16 or later (iOS 17+ target, Swift 6).

```sh
brew install xcodegen
xcodegen generate
open RememberMeChat.xcodeproj
```

Run the core tests anywhere Swift runs (macOS or Linux):

```sh
swift test --package-path Packages/RMCCore
```

## Layout
```
App/                 SwiftUI app (views, AppModel, persistence, design tokens)
AppTests/            hosted unit tests (file store, launch arguments, backup/restore)
AppUITests/          UI smoke tests
Packages/RMCCore/    all rules: parsing, cleanup, vault, scores, profile, backup,
                     requests and deadlines, transparency report, map geometry
                     (Foundation only; builds and tests on Linux)
scripts/             CI, screenshots, privacy check, icon, TestFlight
docs/                brief, decisions, blockers, privacy policy, App Store notes
```

## How CI works
- `.github/workflows/ios.yml` runs `scripts/ci.sh` on a GitHub macOS runner for every push.
- `ci.sh` runs the privacy check, the RMCCore tests, `xcodegen generate`, picks a standard iPhone simulator, runs `xcodebuild test` (unit and UI tests), and takes 17 screenshots with launch arguments (`-RMCResetState`, `-RMCSample`, `-RMCScreen`, …; Debug builds only).
- It writes `build/ci-output/report.md` and force-pushes the results to the `ci-results` branch under `latest/` (report, logs, screenshots).
- `scripts/wait-ci.sh <sha>` waits for a commit's report; `scripts/ci-status.sh <sha>` lists its runs.
- With the App Store Connect secrets set, running the workflow manually with "testflight" ticked uploads a build (`scripts/testflight.sh`).

## Data sources
- `Packages/RMCCore/Sources/RMCCore/Resources/data/services.json`: what each AI keeps, its controls, how to ask the company, and sources. **Last verified 2026-12-05.**
- `Packages/RMCCore/Sources/RMCCore/Resources/data/jurisdictions.json`: deadlines, appeals and regulators. **Last verified 2026-12-05.**
- Menus and policies change. Re-check both files before each release.

## License
MIT, © 2026 The What AI Knows authors. See [LICENSE](LICENSE). Fonts (Inter, Space Grotesk) are under the SIL Open Font License; see `App/Resources/Fonts/OFL.txt`.
