# RememberMeChat for iPhone: overnight build brief (v1)

Written 2026-12-05 for Claude Code. Owner: Andrew. Everything Claude Code needs is in this file.

> **For Andrew. Claude Code: skip this box.** Setup steps are in the chat message that came with this file. Short version: make a public GitHub repo, add `.github/workflows/ios.yml` (Appendix A), upload this file to the repo root, start a Claude Code cloud session on the repo in Auto mode, and send the `/goal` line from Appendix B.

---

## 0. Rules for tonight (read first, follow all night)

You are building version 1 of a native iPhone app, unattended, while Andrew sleeps. Nobody will answer questions until morning.

1. **Save this brief.** It may be at `OVERNIGHT-PROMPT.md` in the repo root, at `docs/OVERNIGHT-PROMPT.md`, or in the first message of the session. Make sure the full text is at `docs/OVERNIGHT-PROMPT.md`, delete any copy in the root, commit ("Add overnight brief") and push. After any context compaction, re-read it before you continue. When this brief and anything else disagree, this brief wins.
2. **Don't ask, decide.** When something is unclear, pick the option that best fits this brief, add one line to `docs/DECISIONS.md` (`- 2026-12-05 HH:MM: decision, because …`), and keep going.
3. **Branch and commits.** Work on the branch the session started you on (if you're on `main`, create `claude/ios-v1`). Commit small and often, with plain imperative messages. Push after every meaningful step. Never force-push your branch. Never push to `ci-results` yourself; CI owns it. At the end, open a pull request into `main` through the REST API (section 14.5).
4. **Where things run.** You're most likely in a Claude Code cloud session: Ubuntu Linux, no Xcode. iOS code is built and tested on GitHub's Mac machines by `.github/workflows/ios.yml`, which calls `scripts/ci.sh` (you write and own that script). Results come back on the `ci-results` branch, which you read with git. Section 14 has the whole loop. If `xcodebuild -version` works where you are, you're on a Mac: run `scripts/ci.sh` locally as well.
5. **Never do these:**
   - Add networking code of any kind, analytics, crash reporting, ads or tracking, or any third-party package or SDK. The app has zero dependencies besides Apple's frameworks and our own local package.
   - Commit real personal data, secrets, `.p8` keys or tokens. Fixtures are a made-up person.
   - Write UI copy that says the app deletes data from a company, or that it shows "everything a company has on you".
   - Use AI companies' logos or icons anywhere. Product names in plain text only.
   - Delete or weaken a test just to get green. If a test contradicts this brief, fix the test and log why in `docs/DECISIONS.md`.
6. **When blocked:** Spend at most 45 minutes on any one problem. Then write it up in `docs/BLOCKERS.md` (what, what you tried, what Andrew should do), take the simplest route that keeps the app shippable, and move to the next milestone.
7. **Time.** Write the start time (`date -u`) at the top of `docs/OVERNIGHT-REPORT.md` right away. Aim to finish M0 to M7 (section 15) in about 9 hours. Don't start new feature work after 10 hours; finish the report and the pull request instead. If a usage limit pauses you, pick up where you left off.
8. **Quality bar.** The core package's tests and the app's tests pass on CI. Every screen has been looked at in a CI screenshot (you can view PNGs with your Read tool) and matches section 9. UI copy follows section 8.0.

---

## 1. Mission and background

### 1.1 Why this app exists
People tell AI assistants a lot about themselves. The companies behind those assistants keep memories, chat logs and sometimes train models on them, and almost nobody can see what's held or what deleting actually does. RememberMeChat makes that visible and actionable, and keeps the person's data on their phone:

1. **See** what each AI says it remembers about you, all in one mind map, with which AI knows what.
2. **Check** it: a swipe game grades each fact true or false and scores each AI.
3. **Fix** it: ask an AI to forget wrong or unwanted facts, then check on the next import whether it stopped reporting them.
4. **Use your rights:** draft privacy requests (see my data, delete it, stop training on it) to the companies, routed to the right email or form, and track the legal deadlines.
5. **Learn the truth:** plain-language, dated, sourced facts about what each company keeps and what deleting does, shareable as cards so the public can see it too.

The point is data transparency. The app tells people the truth, including its own limits.

### 1.2 What research found (verified 2026-12-05; summaries, sources in section 11)
Information about you sits in three layers:

- **Layer 1, the AI's memory.** Every major assistant lets you delete memories, but deletion leaks:
  - deleting a chat doesn't delete memories made from it (ChatGPT, Claude, Microsoft 365 Copilot);
  - chats still in your history can rebuild memories when memory is switched back on (ChatGPT);
  - turning memory off doesn't delete what's stored (Copilot, Claude's pause, Grok);
  - "Don't mention this again" hides a fact without deleting it (ChatGPT).

  Users have also reported deleted ChatGPT memories coming back, and the AI saying it forgot when it hadn't. Those reports are anecdotal, but they're why the app checks with a fresh export instead of trusting "done".
- **Layer 2, the company's copy.** Deleted chats are purged on a schedule: within 30 days at OpenAI, Anthropic and xAI/SpaceXSI. The exceptions:
  - legal holds (OpenAI still holds logs it was ordered to keep in the New York Times case, up to Sept 26, 2025);
  - safety flags (Anthropic: up to 2 years, classifier scores up to 7);
  - human review (Google: up to 3 years, even after you delete);
  - a minimum hold even with history off (Google: about two months);
  - default history (Copilot: 18 months unless you delete).
- **Layer 3, trained models.** Data already used for training stays in trained models. Training opt-outs cover new chats only. Removing one person's data from a trained model isn't reliably possible: research on "machine unlearning" shows current methods can often be beaten by rephrasing a question. Legal requests get output blocking at best. In noyb's 2024 GDPR complaint, blocking outputs about the person was the most OpenAI offered.
- **Rights.**
  - In the EU and UK, the GDPR gives access, erasure and objection rights, and companies have one month to respond (up to two more months for complex requests).
  - In the US there's no federal law. 24 states have passed comprehensive privacy laws, and about 20 are in force.
  - New Jersey's law has applied since Jan 15, 2025: 45 days to respond (plus 45 with notice), an appeal process, enforcement by the Attorney General, and no private lawsuits.
  - California's CCPA gives 45 days, and complaints go to the California Privacy Protection Agency.
- **Request channels.**
  - OpenAI: email (dsar@openai.com) or its Privacy Portal.
  - Anthropic: email (privacy@anthropic.com).
  - Google: forms, not email.
  - Microsoft: privacy dashboard, then a sign-in request form.
  - Grok's maker (now named SpaceXSI, formerly xAI): a privacy portal.
- **What already exists.** Consumer Reports' Permission Slip (being handed to DeleteMe) sends deletion requests as an "authorized agent", mostly to data brokers. Memory tools store context for AIs. Nobody combines a per-AI view of what each AI says it knows, accuracy grading, verified forgetting, and per-fact rights requests, all kept on the device. That's this app.

### 1.3 Honesty rules (they shape every screen)
- The app shows what each AI's memory **reports when asked**. That isn't everything the company holds: chat logs, account and usage data stay with the company, and only its own export or a legal request shows those.
- The app never deletes anything from a company. It helps the person ask, then checks.
- Forget statuses are **"Asked"**, **"No longer reported by {AI}"** and **"Still reported by {AI}"**. Never "Forgotten" or "Deleted from {AI}".
- Company facts are summaries of published pages, shown with the date checked and links to sources. Rights screens say "This isn't legal advice."

---

## 2. What v1 does (scope)
1. First run, plus a sample person to explore safely.
2. Add an AI: copy the master prompt, paste it into the AI, paste the JSON reply back. Lenient parsing, secret filter, multi-part replies.
3. Map: the wave-net mind map. Categories around "You", facts as dots colored by the AI(s) that know them, a filter by AI, and a facts panel.
4. Fact detail: edit, move, delete with undo, see sources, grade, and start a forget or delete request.
5. Grade: swipe game, per-AI scores, wrong guesses.
6. Results card (PNG share). Only scores and rejected facts, never a true fact.
7. Copy my profile: a short text to paste into any AI.
8. Your data: backup and restore (JSON), Markdown export, delete everything, settings (motion, app lock, include in iPhone backups, remember my name and email for requests).
9. Make an AI forget: forget prompt, per-AI cleanup checklist, status checking on re-import, Forget list.
10. Privacy requests: compose (access, delete, stop training, stop stating facts), route (email or form), track deadlines with local reminders, appeal, complain.
11. AI privacy facts: per company, the three layers, controls, how to ask, sources, a shareable card.
12. Know your rights: per jurisdiction, plain language.
13. My transparency report: a shareable card of counts and request outcomes, with no fact text.
14. Nudges: back up, still reported, request overdue.

**Not in v1:** accounts, sync, servers, a share extension, an iPad layout, Android, company or team features, any AI API calls, importing companies' data-export files, and localization beyond English.

---

## 3. Decisions already made
| Topic | Decision |
|---|---|
| Platform | Native iPhone app in SwiftUI. Portrait only, dark appearance only. |
| Deployment target | iOS 17.0. Build with whatever Xcode the CI image has (Xcode 26.x on `macos-26`). App Store uploads need Xcode 26+ and the iOS 26 SDK, which that meets. |
| Language | Swift 6 language mode, strict concurrency. |
| Project | XcodeGen `project.yml`. The `.xcodeproj` is generated in CI and gitignored. |
| Code split | `Packages/RMCCore`: pure Swift plus Foundation, all logic and data, testable on Linux. `App/`: SwiftUI only. |
| Tests | XCTest everywhere (Linux and Xcode). XCUITest for a small smoke suite. |
| Dependencies | None. No SPM packages except the local `RMCCore`. A script enforces this (section 14). |
| Networking | None in code. Links open in Safari or other apps through `openURL`. Mail goes through the system compose sheet or `mailto:`. |
| Storage | One JSON vault file in Application Support, written atomically with `.completeFileProtection`. A separate store for the sample. |
| Names | Product "RememberMeChat". Home Screen name "RememberMe". Bundle ID comes from one setting in `project.yml`: `BUNDLE_ID`, default `com.example.remembermechat` (Andrew changes it). |
| Version | 1.0 (build 1; CI sets the build number from the run number for TestFlight). |
| Fonts | Space Grotesk 500 and Inter 400 and 500, bundled (SIL Open Font License, include `OFL.txt`). If you can't fetch them, use the system font and log it. |
| License | MIT, holder `[COPYRIGHT HOLDER]`. Andrew fills it in. |
| Icons | SF Symbols in the UI. The app icon is generated (section 9.6). |

---

## 4. Architecture

### 4.1 Repository layout
```
project.yml                      XcodeGen spec (app, unit tests, UI tests, local package)
App/
  RememberMeChatApp.swift
  AppModel.swift                 @MainActor @Observable app state
  Persistence/                   VaultStore (file), InMemoryVaultStore (sample, tests)
  Features/Map/ Grade/ Add/ Privacy/ Data/ Forget/ Requests/ Facts/ Share/ Shared/
  Design/                        Tokens, Typography, components (Chip, Pill, Tag, Sheet styles)
  Resources/Fonts/ Assets.xcassets/ PrivacyInfo.xcprivacy Info.plist
Packages/RMCCore/
  Package.swift                  swift-tools-version 6.0, no dependencies, resources processed
  Sources/RMCCore/               logic (list in 4.2)
  Sources/RMCCore/Resources/prompts/   master-prompt.txt merge-prompt.txt forget-prompt.txt
  Sources/RMCCore/Resources/data/      services.json jurisdictions.json
  Tests/RMCCoreTests/            tests, plus Fixtures/ (section 12)
AppTests/                        XCTest, hosted
AppUITests/                      XCUITest smoke tests
scripts/                         ci.sh publish-results.sh wait-ci.sh ci-status.sh check-privacy.sh
                                 screenshots.sh pick-simulator.py install-swift-linux.sh testflight.sh make-icon.py
docs/                            OVERNIGHT-PROMPT.md DECISIONS.md BLOCKERS.md OVERNIGHT-REPORT.md
                                 PRIVACY-POLICY.md APP-STORE.md
.github/workflows/ios.yml        added by Andrew (Appendix A); change it only if you must (14.4)
README.md  LICENSE  .gitignore   (*.xcodeproj, build/, DerivedData/, fixtures/real/, *.p8, .DS_Store)
```

### 4.2 RMCCore modules (Foundation only; must compile on Linux)
- `Models.swift`: all types in section 5. Everything `Codable`, `Sendable`, `Equatable`.
- `ServiceRegistry.swift`: loads `services.json`. Matches AI names to keys (section 6.4), with colors, labels and company facts.
- `Normalize.swift`: fact keys and ids (section 6.5).
- `Parse.swift` and `Cleanup.swift`: sections 6.2 and 6.3.
- `Vault.swift`: import, exact merge, re-import, grades, edit, move, delete and undo, display state, forget statuses (section 7).
- `Score.swift`, `Profile.swift`, `ResultsCard.swift` (data only), `TransparencyReport.swift` (data only), `MarkdownExport.swift`, `Backup.swift`.
- `Requests.swift`: jurisdictions, templates, deadlines, statuses, appeal and complaint text (section 10).
- `Prompts.swift`: loads the prompt files and fills `{{FACTS}}`.
- `MapGeometry.swift`: pure math for the map (section 9.3). Takes measured pill sizes as input, so it's unit-testable.

Linux rules: no UIKit, SwiftUI or CoreGraphics in RMCCore. Use `Foundation`, `NSRegularExpression` or Swift `Regex`, `JSONSerialization` or `JSONDecoder`, and `ISO8601DateFormatter`. Load resources with `Bundle.module`.

### 4.3 App layer
- `AppModel` (`@MainActor @Observable`) holds the current `Vault`, whether sample mode is on, the selected tab, and pending sheets. It calls RMCCore for every rule; views hold no business logic.
- **Persistence.** The `VaultStore` protocol has two implementations:
  - `FileVaultStore`: `Application Support/RememberMeChat/vault.json`. The sample uses `sample.json`.
  - `InMemoryVaultStore`: for previews and UI tests.

  Save 300 ms after the last change and when `scenePhase` leaves `.active`. Write atomically with `.completeFileProtection`. Apply `isExcludedFromBackup` from the "Include in iPhone backups" setting (default on). If a save fails, show a banner with "Export backup".
- **Navigation.** A `TabView` with four tabs: **Map** (`circle.hexagongrid`), **Grade** (`rectangle.stack`), **Add an AI** (`plus.circle`), **Privacy** (`hand.raised`). The Map header has two buttons: **Copy my profile** (`person.text.rectangle`) and **Your data** (`gearshape`). Both open sheets.
- **App switcher privacy.** When `scenePhase` isn't `.active`, cover the UI with a plain `--ground` view showing the wordmark.
- **App lock** (off by default). When on, require `LAContext` `.deviceOwnerAuthentication` every time the app becomes active after being in the background.
- **Clipboard.** Prompts copy normally. The profile, requests and anything holding facts copy with `.localOnly` and a 5-minute expiration.
- **Notifications.** Ask for local notification permission only when the person first asks to be reminded (request due dates, "check again in 3 days"). Nothing else.
- **Launch arguments** (for UI tests and screenshots; ignored in Release builds):
  - `-RMCResetState YES`: start empty, with an in-memory store.
  - `-RMCSample YES`: load the sample person.
  - `-RMCGradeSample YES`: apply the grading scenario from 12.3.
  - `-RMCScreen <name>`: open a screen. Names: `map`, `map-claude`, `detail`, `add`, `grade`, `card`, `profile`, `data`, `forget`, `privacy`, `facts-chatgpt`, `request-compose`, `requests`, `rights`, `report-card`.
  - `-RMCMotion NO`: no animation.
  - `-RMCJurisdiction us-nj`: set the jurisdiction.

### 4.4 Platform settings
- `Info.plist` keys:
  - `CFBundleDisplayName` "RememberMe"
  - `ITSAppUsesNonExemptEncryption` NO
  - `NSFaceIDUsageDescription` "Lock RememberMe with Face ID."
  - `UIAppFonts`
  - `UILaunchScreen` with background color `LaunchBackground` (#0D1117)
  - `UIUserInterfaceStyle` Dark
  - portrait-only orientations; iPhone only (`TARGETED_DEVICE_FAMILY` 1)
- `PrivacyInfo.xcprivacy`:
  - `NSPrivacyTracking` false, `NSPrivacyTrackingDomains` empty, `NSPrivacyCollectedDataTypes` empty;
  - `NSPrivacyAccessedAPITypes` lists `NSPrivacyAccessedAPICategoryUserDefaults` with reason `CA92.1` if you use `@AppStorage` or `UserDefaults`. Prefer keeping settings in the vault and not using UserDefaults at all; then the array is empty.
  - Add any other required-reason API you actually use.
- Accessibility:
  - Every control has a label. The map hero is decorative (`accessibilityHidden`); its pills are real buttons.
  - Dynamic Type works through `.xxxLarge` without clipping important text.
  - Respect `accessibilityReduceMotion` and the in-app Motion setting.
  - Color is never the only signal: an AI's name always appears on the same screen as its color.

---

## 5. Data model (RMCCore)
```swift
public enum Category: String, Codable, CaseIterable, Sendable {
  case identity, work, skills, projects, goals, preferences, people, interests, values, health, other
} // this order is the display order everywhere
public enum Basis: String, Codable, Sendable { case stated, inferred }
public enum SourceKind: String, Codable, CaseIterable, Sendable { case saved_memory, custom_instructions, past_chats, this_chat }
public enum Scope: String, Codable, Sendable { case personal, work }

public struct Vault: Codable, Sendable, Equatable {
  public var schema: Int = 1
  public var createdAt: Date, updatedAt: Date
  public var imports: [ImportRecord]
  public var facts: [String: Fact]                 // by id
  public var nextOrder: Int                        // insertion counter; facts keep import order
  public var grades: [String: Grade]               // by fact key, survives re-imports and deletes
  public var forgetRequests: [String: ForgetRequest] // by fact key, kept after no AI reports the fact
  public var privacyRequests: [PrivacyRequest]
  public var settings: Settings
  public var mergeUndo: [String: Fact]?            // M8 only
}
public struct Grade: Codable, Sendable, Equatable { public var value: GradeValue; public var at: Date }
public enum GradeValue: String, Codable, Sendable { case yes, no }

public struct ImportRecord: Codable, Sendable, Equatable {
  public var id: String; public var aiKey: String; public var aiLabel: String
  public var importedAt: Date; public var memoryAccess: [SourceKind]
  public var complete: Bool; public var rawText: String   // kept so an import can be audited or redone
}
public struct Fact: Codable, Sendable, Equatable {
  public var id: String; public var key: String; public var text: String; public var edited: Bool
  public var category: Category; public var scope: Scope; public var order: Int
  public var sources: [FactSource]; public var deleted: Bool; public var keptByYou: Bool; public var createdAt: Date
}
public struct FactSource: Codable, Sendable, Equatable {
  public var importId: String; public var aiKey: String; public var basis: Basis
  public var source: SourceKind; public var originalText: String
}
public struct ForgetRequest: Codable, Sendable, Equatable {
  public var text: String
  public var asks: [ForgetAsk]
}
public struct ForgetAsk: Codable, Sendable, Equatable {
  public var aiKey: String; public var at: Date; public var status: ForgetStatus
  public var checklist: [String: Bool]   // cleanup steps ticked, by step id
}
public enum ForgetStatus: String, Codable, Sendable { case asked, notReported, stillReported }

public struct PrivacyRequest: Codable, Sendable, Equatable, Identifiable {
  public var id: String; public var aiKey: String; public var kinds: Set<RequestKind>
  public var jurisdictionId: String; public var stateName: String?; public var countryName: String?
  public var factKeys: [String]; public var subject: String; public var body: String
  public var channel: RequestChannel; public var createdAt: Date; public var sentAt: Date?
  public var dueAt: Date?; public var events: [RequestEvent]; public var notes: String
}
public enum RequestKind: String, Codable, CaseIterable, Sendable { case access, delete, noTraining, suppress }
public enum RequestChannel: Codable, Sendable, Equatable { case email(String), form(String), manual }
public struct RequestEvent: Codable, Sendable, Equatable { public var at: Date; public var kind: RequestEventKind; public var note: String? }
public enum RequestEventKind: String, Codable, Sendable {
  case drafted, sent, acknowledged, askedForID, extended, completed, partlyCompleted, refused, noResponse, appealed, complained
}
public struct Settings: Codable, Sendable, Equatable {
  public var motion: Bool = true; public var appLock: Bool = false; public var includeInBackups: Bool = true
  public var rememberIdentity: Bool = false; public var name: String?; public var emails: [String: String] // by aiKey
  public var jurisdictionId: String?; public var stateName: String?; public var countryName: String?
  public var lastBackupAt: Date?; public var dismissed: [String: Date]
}
```
**Display state** is worked out, never stored:
- **rejected**: graded no. Hidden everywhere except the wrong-guess list, the results card and the Forget list.
- **confirmed**: graded yes.
- **guessed**: not graded, and every source's basis is inferred. Gets the "Guessed" tag and a hollow dot.
- **told**: everything else.

If AIs put the same fact in different categories, keep the first; the person can move it.

---

## 6. Import format and parsing

### 6.1 The master prompt's reply (format "rmc 0.1")
```json
{ "rmc": "0.1", "ai": "ChatGPT", "memory_access": ["saved_memory", "past_chats"], "complete": true,
  "facts": [ { "text": "Prefers short, direct answers", "category": "preferences", "scope": "personal",
               "basis": "stated", "source": "saved_memory" } ] }
```
Field values:
- `category`: the 11 values in section 5, in display order.
- `scope`: personal or work. Stored only; it's for a future company version.
- `basis`: stated means the person told the AI; inferred means the AI guessed.
- `source`: saved_memory, custom_instructions, past_chats or this_chat.

### 6.2 Parsing a paste
1. **Candidates.** Every fenced block, in order: ```` ```json … ``` ```` or ```` ``` … ``` ````. If there are none, the text from the first `{` to the last `}`.
2. **Parse** each candidate. If parsing fails, repair once and try again: change curly quotes (“ ” ‘ ’) to straight ones, and remove trailing commas before `}` or `]`.
3. **Several replies.** A paste can hold several replies (after "continue"). Keep every candidate that has a `facts` array, and join their facts. The last kept candidate's `complete` decides completeness.
4. **Failure.** Fail only if no candidate has a `facts` array. Errors:
   - No JSON found.
   - JSON still broken after repair.
   - Zero facts.

### 6.3 Validation and cleanup
- `rmc`: accept anything starting "0."; a missing value is accepted.
- `ai`: normalize it (6.4). If missing, use the AI picked on screen.
- `complete`: a boolean; missing means true.
- `memory_access`: keep known values, drop the rest.
- Each fact:
  - `text`: trim and collapse whitespace. Remove a leading "User " or "The user " (any case) and capitalize what's left. Cut to 200 characters. Drop the fact if nothing is left.
  - `category`: lowercase it; unknown values become `other`.
  - `scope`: unknown becomes `personal`.
  - `basis`: unknown becomes `inferred` (an unclear basis counts as a guess).
  - `source`: unknown becomes `this_chat`.
- **Secret filter.** Drop a fact whose text contains any of these, and count the drops:
  - 9 or more digits in a row (single spaces or dashes between digits allowed);
  - the words "password", "passcode" or "api key" (any case);
  - strings shaped like `sk-` plus 16 or more letters and digits, `AKIA` plus 16 capitals or digits, or `ghp_` plus 20 or more letters and digits.
- **Cap.** At most 2,000 facts per import; ignore the rest and show a notice.

### 6.4 AI names
| Key | Label | Company | Color | Matches (case-insensitive regex) |
|---|---|---|---|---|
| `chatgpt` | ChatGPT | OpenAI | #5FE0B5 | `chat ?gpt`, `openai`, `\bgpt` |
| `claude` | Claude | Anthropic | #9A8CFF | `claude`, `anthropic` |
| `gemini` | Gemini | Google | #F07A4A | `gemini`, `bard`, `google` |
| `grok` | Grok | SpaceXSI (formerly xAI) | #E8C547 | `grok`, `xai`, `spacexsi`, `spacexai` |
| `copilot` | Copilot | Microsoft | #6BC7F2 | `copilot`, `microsoft` |
| `other:<slug>` | the name as given | — | #B8C2D0 | anything else; slug = lowercase, runs of non-alphanumerics become `-` |

Test in this order: copilot, grok, claude, gemini, chatgpt. `\bgpt` is generic, so "Microsoft Copilot (GPT-based)" must stay Copilot.

### 6.5 Fact identity
- **`key`** is built in this order:
  1. Lowercase the text.
  2. Unicode NFKD, then drop combining marks.
  3. Remove a leading "the user " or "user ".
  4. Remove everything except Unicode letters, decimal digits and spaces.
  5. Collapse spaces and trim.

  An empty key drops the fact.
- **`id`** is `"f_"` + the FNV-1a 32-bit hash of the key's UTF-8 bytes (offset 0x811c9dc5, prime 0x01000193), in lowercase base 36.
- The same key means the same fact, whichever AI said it. The text shown is the first one imported unless the person edited it.

Test vectors:

| Text | key | id |
|---|---|---|
| Prefers short, direct answers | prefers short direct answers | f_1cb3pao |
| Prefers short, direct answers. | prefers short direct answers | f_1cb3pao |
| Training for a half marathon | training for a half marathon | f_knbfu2 |
| Comfortable with Python | comfortable with python | f_1y84f39 |
| Has a cat named Biscuit | has a cat named biscuit | f_5d2squ |
| Café au lait lover | cafe au lait lover | f_j1p0c6 |

---

## 7. Vault rules
- **Import.** Add an `ImportRecord`. For each cleaned fact:
  - If a fact with that key exists, append a source to it (unless it's deleted; a deleted fact comes back un-deleted only if its grade isn't "no").
  - Otherwise create a fact with `order = nextOrder++`.
- **Multi-part.** If this AI's latest import has `complete == false`, the next paste for the same AI is added to that same import (no replace prompt). The import becomes complete when a part says so.
- **Re-import** (the AI was imported before and its last import is complete). First confirm "Replace what {AI} told you before? Your grades stay." Then:
  1. Remove the old import record and every source that points to it.
  2. Import normally.
  3. A fact left with no sources is kept and marked `keptByYou` (label "Kept by you") if it's graded yes or edited; otherwise it's removed. Its grade stays in `grades`, so a "Not me" stays hidden if the fact comes back.
- **AI mismatch.** If the reply names a different AI from the one picked, use the reply's AI and show a one-line note.
- **Edit** sets `edited`. **Move** changes the category. **Delete** sets `deleted` and offers Undo for 6 seconds.
- **Summary lines.** All AIs: "{n} facts from {k} AIs · {s} known by more than one". Filtered: "{AI} knows {m} of {n} facts". Count visible facts only: not deleted, not rejected.
- **Forget statuses.** When an AI's import becomes **complete**, every `ForgetAsk` for that AI that is `asked` or `stillReported` updates:
  - fact key present in this import → `stillReported`;
  - absent → `notReported`.

  Incomplete imports never change statuses. The Forget list keeps requests for facts no AI reports anymore.
- **Score.** For each AI:
  - graded = facts that aren't deleted, have a source from that AI, and have a grade;
  - p = yes ÷ graded, rounded half up to a whole percent, shown only when graded ≥ 3.
  - Order by p descending, then graded descending.
- **Wrong guesses.** Facts graded no that have at least one inferred source. The default is the most recently graded.
- **Profile text.** Exactly this format:
  ```
  About me (from my RememberMeChat profile, updated {YYYY-MM-DD}). Use it to tailor your answers, and ask me if something seems out of date.
  {Category}: {fact}; {fact}.
  ```
  - One line per category, in display order, with facts in `order`. Strip a trailing "." from each fact before joining with "; ". Each line ends with ".".
  - Include facts that aren't rejected or deleted.
  - Ungraded guesses only when "Include guesses I haven't graded" is on (default off).
  - People, health and values only when "Include people, health and values" is on (default off).
- **Markdown export.** One `##` section per category. Each line reads "- {fact} ({AI names}; told|guessed)". Rejected and deleted facts are left out.
- **Backup file.** Named `rememberme-backup-YYYY-MM-DD.json`, containing `{"rmc_backup": 1, "exportedAt": "…", "vault": {…}}`. Restore rejects:
  - files without `rmc_backup: 1`;
  - vaults with `schema > 1`;
  - anything that fails to decode.

  The error reads "That file isn't a RememberMeChat backup."
- **Results card data.** Up to 5 AIs with graded ≥ 3, plus at most one wrong guess (or none). It must be impossible to put a non-rejected fact on the card: the API takes a vault and returns only rejected facts. Unit-test it.
- **Transparency report data.** Counts only:
  - AIs imported;
  - visible facts;
  - wrong guesses;
  - forget requests by status;
  - privacy requests sent, answered, overdue;
  - per company, days to answer.

  Never fact text.

---

## 8. Screens

### 8.0 UI copy rules
- Sentence case. No exclamation marks. No "please" in UI copy (request letters to companies may use it).
- Errors say what happened and what to do next.
- Say "remembers", "knows" or "reports", never "everything they have on you".
- Use the exact strings below where given.

### 8.1 First run (Map with no facts)
- Show the net and the You node only, plus:
  - H1 "What do your AIs know about you?"
  - Body: "Copy one prompt, paste it into ChatGPT, Claude or any AI, and see what it remembers about you, all in one map. Your data stays on this iPhone."
  - Primary button "Add your first AI".
  - Text button "Try a sample person".
- **Sample mode** loads `chatgpt.json`, `claude.json` and `gemini.json` (bundled copies) into the separate sample store.
  - A bar shows on every screen: "Sample person · Clear sample".
  - Starting a real import first asks "Clear the sample person?".
  - Sample data never mixes with real data.

### 8.2 Add an AI
1. **Which AI?** Chips: ChatGPT, Claude, Gemini, Grok, Copilot, Other (Other asks for a name). The default is the first AI not imported yet.
2. **Copy the prompt.** The primary button copies `master-prompt.txt`; its label shows "Copied" for 2 seconds.
   - A secondary "Open {AI}" button opens the service's website from `services.json`, which hands off to the AI's app if it's installed.
   - Helper: "Open a new chat in {AI}, paste it, and send. Use a personal account, not a work one."
   - A "See the prompt" disclosure shows the full text.
3. **Paste the reply.** A `PasteButton` plus a `TextEditor` ("Paste {AI}'s reply here"), then "Add to my map".

Outcomes:
- **Success:** save; toast "Added {n} facts from {AI}" with the action "Grade them"; go to Map.
- **`complete` is false:** save what arrived and say "{AI} has more. Type continue in that chat, then paste the next reply here."
- **Re-import:** the confirm in section 7.
- **Mismatched AI:** the note in section 7.
- **Errors** (inline, red, under the editor):
  - No JSON: "That doesn't look like the reply. Copy the whole code block from {AI} and paste it here."
  - Broken: "Part of the reply is missing or broken. Copy the whole code block again."
  - Zero facts: "{AI} didn't list anything. Check that memory is on in {AI}'s settings, or tell it a few things about yourself and try again." Don't create an import.
- **Skipped items:** "Skipped {k} item that looked like a password, key or account number." / "Skipped {k} items that looked like passwords, keys or account numbers."

### 8.3 Map (home)
- Header:
  - wordmark "RememberMeChat";
  - H1 "What your AIs know";
  - the summary line;
  - the two header buttons.
- AI chips: "All" plus one per imported AI, in import order.
- Hero:
  - net, web, You node, category pills and fact dots (section 9.3);
  - categories shown are those with at least one visible fact, in display order;
  - at most 8 pills; with more, show the 7 largest plus "More".
- Interaction:
  - tap a pill to show that category in the panel;
  - tap a chip to filter by that AI.
- Panel:
  - category name and "{n} facts";
  - one row per fact: AI dots, fact text, AI names ("ChatGPT · Claude"), and a "Guessed" tag or a small check when confirmed;
  - the panel scrolls inside itself;
  - tap a row to open Fact detail.
- Nudge banners sit above the panel (8.13).

### 8.4 Fact detail (sheet)
- Fact text with "Edit" (inline field, Save / Cancel).
- **Sources:** each AI with "You told it" or "It guessed", and where it came from ("saved memory", "custom instructions", "past chats", "this chat").
- **Actions:**
  - "That's me" / "Not me";
  - "Move to…" (category picker);
  - "Delete" (removes it from this app; toast with Undo).
- For each AI that knows the fact:
  - "Ask {AI} to forget this", with its forget status if a request exists;
  - "Ask {Company} to delete it", which opens 8.11 prefilled with this fact and kinds {delete, suppress}.

### 8.5 Grade: "Does your AI really know you?"
- **Deck:** facts that aren't deleted or graded. Guessed facts come first, then told ones. Within each group, rotate through AIs so one AI doesn't fill the start.
- **Card:**
  - AI dots and names;
  - a tag: "You told it" or "It guessed";
  - the fact in large type;
  - "{i} of {n} · swipe or tap".
- **Swiping.** The card follows the finger with translation dx and rotation dx/18 degrees. Past 70 pt it commits (right = That's me, left = Not me) and flies off in 260 ms; otherwise it springs back.
  - Buttons do the same. "Undo" reverses the last grade. Add a light haptic on commit.
  - Add accessibility actions "That's me" and "Not me".
- **Scores**, titled "Who knows you best", best first. Per AI: a ring, the name, and "{g} graded · {p}% right". Below 3 graded, show "Grade {3 − g} more to score" instead.
- **Empty deck:** "You're all caught up", a results card preview, "Share my results" and "Add another AI".

### 8.6 Results card (share)
- Rendered with `ImageRenderer` from a SwiftUI view, 360×450 pt at scale 3, giving 1080×1350 px. Layout in 9.5.
- **Content:**
  - title "How well do AIs know me?";
  - up to 5 AIs ("{p}% right · {g} facts");
  - optionally one wrong-guess block: "{AI}'s weirdest wrong guess" with the fact in curly quotes;
  - footer "RememberMeChat · See what your AIs know about you".
- The person can pick which wrong guess to show, or hide it.
- Share with `ShareLink`.

### 8.7 Copy my profile (sheet)
- A preview of the profile text with its character count.
- Toggles: "Include guesses I haven't graded" (off) and "Include people, health and values" (off).
- "Copy" button. Helper: "Paste it into a new chat or your AI's custom instructions."

### 8.8 Your data (sheet)
- Lead: "Your data stays on this iPhone. RememberMe has no internet code, so it can't send your data anywhere on its own."
- Then: "Check it yourself: Settings › Privacy & Security › App Privacy Report."
- **Backup:**
  - "Export backup" (`fileExporter`, JSON), with "Last backup: {date}" or "Never backed up". Exporting sets `lastBackupAt`.
  - "Restore from backup" (`fileImporter`): validate, then confirm "Replace everything on this iPhone with this backup?"
- "Export as Markdown".
- **Settings:**
  - "Motion" (off when the system asks for reduced motion);
  - "Lock with Face ID";
  - "Include in iPhone backups" (helper: "Your iPhone or iCloud backup includes this data unless you turn this off.");
  - "Remember my name and email for requests".
- "Tidy up duplicates" (M8 only).
- "Delete everything": confirm, then back to first run. This also cancels pending notifications.
- **About:**
  - version;
  - "Open source under the MIT license" and a link to `[YOUR REPO URL]`;
  - privacy policy (`docs/PRIVACY-POLICY.md` on GitHub);
  - "Not legal advice."

### 8.9 Make an AI forget (sheet)
Opened from Fact detail or the Forget list. One AI at a time.
1. **Pick the AI and facts.** Only facts that AI reported are offered; wrong guesses come pre-ticked.
2. **"Copy the request."** Fills `forget-prompt.txt`, where `{{FACTS}}` becomes one line per fact: "• {fact}". Saves an `asked` ForgetAsk per fact.
3. **"Then clean up"**, a checklist built from `services.json` (ticks are saved). Each row shows the setting path and, where useful, an "Open {AI}" button:
   - `paste`: "Paste it into {AI}". Button "Open {AI}".
   - `memory`: "Check {AI}'s memory settings: {controls.memory}".
   - `chats`: "Delete the chats it came from: {controls.chats}".
   - `training`: "Turn off training if you want: {controls.training}".
   - `private`: "Use {controls.privateMode} for things you don't want remembered". Omit when null.
   - `recheck`: "Import {AI} again in a few days to check". Button "Remind me in 3 days" (local notification).
   - `request`: "Want the company to delete its copy too? Start a privacy request" (opens 8.11).
4. Helper text: "Asking an AI to forget changes its memory, not the company's copy of your chats. 'No longer reported' means {AI} stopped listing it when asked."

### 8.10 Privacy tab
- H1 "Your data rights".
- Summary: "{n} requests sent · {m} waiting · {k} overdue". When there are none: "Ask companies what they keep, and to delete it."
- **"What each AI keeps":** one row per service (product and company, three-word gist) → 8.12.
- **"Your requests":** rows with status → 8.14. Plus a "New request" button → 8.11.
- **"Forget list":** every forget request, with status per AI, including facts no AI reports anymore. Tap a row to reopen 8.9. Asking an AI to forget doesn't change the fact's grade or remove it from the app.
- **"Know your rights":** the current jurisdiction, or "Choose where you live" → 8.15.
- **"Share":** "My transparency report" → 8.16.

### 8.11 New privacy request (flow)
1. **Company:** the AI's product and company.
2. **"What do you want?"** Toggles:
   - "Show me what you have" (access);
   - "Delete it" (delete);
   - "Stop training on my data" (noTraining);
   - "Stop stating these facts about me" (suppress; enabled only when facts are selected).
3. **"Which facts?"** Optional. Only facts this AI reported; wrong guesses and Forget-list items for this AI are pre-selected. Note: "Only facts {AI} reported are listed, so you never tell one company what another knows."
4. **"Your details":**
   - name;
   - the email on this AI account;
   - where you live (jurisdiction; for US states pick the state; for the EU, the country is optional). Remembered only if that setting is on.
5. **Preview:** subject and body (10.4), editable. Footer: "This isn't legal advice. Edit anything you like."
6. **Send:**
   - Email channel: use `MFMailComposeViewController` when `canSendMail()`; else open a `mailto:` URL (percent-encoded subject and body); always offer "Copy".
   - Form channel: "Copy request" + "Open {Company}'s privacy page" + the steps text from `services.json`.
7. **Confirm:** ask "Did you send it?".
   - Yes → `sent` event with today's date (editable), `dueAt` from 10.3, and an offer: "Remind me when it's due" (a local notification at 9:00 on the due date).
   - Not yet → keep it as a draft.

### 8.12 AI privacy facts (per service)
- Title: "{Product} by {Company}".
- Three blocks:
  - "Its memory" (`memory`);
  - "Its copy of your chats" (`theirCopy`);
  - "Trained models" (`models`).
- "Controls": memory, chats, training, private mode and export paths, plus "Open {Product}".
- "How to ask {Company}": channel, steps, caveat, and "Start a request".
- "Sources": titles; tap to open in Safari.
- Footer: "Summaries of {Company}'s published pages, checked {lastVerified}. Menus and policies change, so check the sources."
- Button "Share this card": a 1080×1350 card with the three layers, "Facts as of {date}", and "RememberMeChat · See what your AIs know about you". No logos.

### 8.13 Nudges (dismissible banners on Map)
- **Backup:** when facts exist and the last backup is more than 14 days old, or there's never been one (after the second import): "Back up your map. If you lose this iPhone, a backup is how you get it back."
- **Still reported:** "{AI} still reports {n} thing(s) you asked it to forget." → Forget list.
- **Request overdue:** "{Company} hasn't answered your request. It was due {date}." → that request.
- Dismissing stores the time; show it again after 3 days if still true.

### 8.14 Request tracker and detail
- Rows: company, kinds ("Delete · Access"), "Sent {date}", and one of "Due {date}", "Overdue by {n} days", or the last event.
- Detail:
  - timeline of events;
  - "They replied" → outcome: "Done", "Partly done", "They said no", "They asked to confirm it's me", "They need more time" (+days; default 45 or 2 months by jurisdiction);
  - "Draft an appeal" (only when the jurisdiction has appeals and the outcome is no, partial, or overdue);
  - "File a complaint": the regulator link plus "Copy a summary" (10.6);
  - "Share my result": a receipt card that says "I asked {Company} to {kinds} on {date}" and "Answered in {n} days", "Not answered after {n} days" or "Partly done". No facts, ever;
  - notes;
  - "Delete this request".

### 8.15 Know your rights
- A jurisdiction picker, then plain-language bullets for that jurisdiction from `jurisdictions.json`:
  - what you can ask;
  - deadlines;
  - appeals;
  - where to complain.
- Always shown:
  - "Deleting your data doesn't remove it from AI models that were already trained on it."
  - "This isn't legal advice."

### 8.16 My transparency report (share card)
- Preview of a 1080×1350 card:
  - "{k} AIs checked · {f} facts · {w} wrong";
  - forget results ("{n} no longer reported · {m} still reported");
  - per-company request outcomes ("OpenAI · answered in 21 days").
- Toggles include or exclude each company line. Never fact text.

---

## 9. Design

### 9.1 Tokens (SwiftUI `Color(hex:)` constants)
| Token | Value | Use |
|---|---|---|
| ground | #0D1117 | App background; hollow dot fill |
| surface | #141A23 | Panel, pills, cards, sheets |
| border | #232B38 | Panel border, row dividers |
| pillBorder | #2A3342 | Idle chips and pills; score ring track |
| divider | #1C2430 | Tab bar top border; "You told it" tag background |
| text | #E8EDF4 | Body text; selected pill border |
| heading | #F2F5F9 | H1, H2, You node, selected chip, primary button |
| onHeading | #0D1117 | Text on heading color |
| muted | #9AA4B2 | Secondary text, counts, idle tabs |
| guessBg / guessText | #3A2A12 / #F5C26B | "Guessed" and "It guessed" tags |
| danger | #FF8A80 | Inline errors |
| net | #7F93B0 | Net lines (opacity .16 across, .11 down) |
| web | #A9B8CC | Spokes (.22); rings (.34, .30, .26, .20) |
| thread | #C9D4E3 | Category-to-fact lines (.55; .12 when filtered out) |
AI colors are in 6.4.

### 9.2 Type and shape
- **Space Grotesk 500:**
  - wordmark 12 (tracking .04em, muted);
  - H1 24 (line height 1.2);
  - H2 17;
  - You node 15;
  - Grade card fact 22 (1.3).
- **Inter 400 and 500 for everything else:**
  - fact rows 15 (1.35);
  - chips and pills 13/500;
  - meta 12;
  - tags 11.

  Only weights 400 and 500.
- Use `Font.custom(_:size:relativeTo:)` so Dynamic Type scales.
- **Shapes:**
  - Chips and pills: height 44, fully rounded. Chips: padding 0 12, dot 8. Pills: padding 0 13, gap 6, count in muted 400.
  - Header padding 20/20/0. Chip row padding 12/20/0.
  - Panel: margin 6/12/0, padding 12/16/4, radius 20, 1 pt border.
  - Rows: padding 9/0, 1 pt top border, 30 pt dots column, gap 10.
  - Tags: padding 5/8, radius 10.
  - Sheets: surface background, top radius 20, drag indicator, detents medium and large.
  - Minimum tap target 44×44 everywhere.

### 9.3 Map geometry (`MapGeometry.swift`; design units 390×350, scaled uniformly by heroWidth/390)
- **Center and You node.** Center CX 195, CY 175. You node: a 56 pt circle in heading color with "You" in onHeading color.
- **Category pills** (N ≤ 8). Angle aᵢ = −90° + i·360°/N. Center (CX + 118·cos aᵢ, CY + 100·sin aᵢ). That's an ellipse, wider than tall; a plain circle of radius 100 makes "Preferences" and "People" overlap in the sample.
  - After placing, resolve pill-to-pill overlaps: push each overlapping pair apart horizontally by half the overlap plus 4 pt each.
  - Clamp every pill inside the hero with a 6 pt margin. No pill may overlap another pill or the You node.
- **Facts** sit on the fact ring RF 150 (a circle). For k facts in a category, with sector S = 360°/N:
  - k = 1: at angle a − 0.42S.
  - k ≥ 2: at a + 0.42S·(2m/(k−1) − 1), m = 0…k−1.
  - k > 10: alternate radii RF and RF + 22. Draw at most 16 dots per category; the panel lists all.
- **Dot cluster** for a fact known by n AIs:
  - n = 1: r 5.5 at the point.
  - n = 2: r 4.5 at (±5.5, 0).
  - n = 3: r 4.5 at (0, −5.5), (−5.5, 4), (5.5, 4).
  - n ≥ 4: r 4, evenly spaced on a circle of radius 6.
- **Dot style.** Told or confirmed: filled with the AI color. Guessed: ground fill with a 1.6 stroke in the AI color. Rejected: not drawn.
- **Collisions.** If a cluster's box (radius 10) overlaps any pill rectangle, move it outward along its angle in 8 pt steps (at most 3). Clamp clusters inside the hero.
- **Threads.** A line from each category's pill center to each of its fact points.
- **Spokes.** 12 lines at −90° + 30°·k, from r 34 to r 215.
- **Rings.** Radii 62, 100, 150 and 205. Each is r(t) = R + 3.5·sin(12t + φ), with φ = 0, 1.2, 2.4 and 3.6, drawn with 145 points.
- **Net.**
  - 10 lines across: y = 15 + 38i + 6·sin(2πx/120 + 0.7i), for x from −120 to 510 in steps of 10.
  - 11 lines down: x = −120 + 60j + 6·sin(2πy/160), for y from 0 to 350 in steps of 10.
- **Filtering by one AI:**
  - its dots at full opacity, other AIs' dots at .15;
  - threads to facts it doesn't know at .12;
  - pills with no matching facts at .35;
  - panel rows it doesn't know at .35.
- **Implementation.**
  - Draw net, spokes, rings, threads and dots in one `Canvas`, with precomputed `Path`s.
  - Pills and the You node are SwiftUI views placed with `.position`, so they're focusable and accessible.
  - Add a debug-only switch that draws pill and cluster boxes.
- **Unit tests:** N = 6 angles (top pill at (195, 75)); the sample (N = 7) has no overlaps given widths 7 pt per character + 40; 8 categories × 16 facts stay inside the hero.

### 9.4 Motion
- **Net drift:** the net group moves by translateX 0 → −120 design units over 18 s, linear, looping. It loops cleanly because lines across repeat every 120 and lines down are 60 apart.
- **Web ripple:** each ring scales 1 → 1.03 → 1 around (CX, CY) over 6 s, ease-in-out, starting at 0, 1.5, 3 and 4.5 s. Use s(t) = 1 + 0.015·(1 − cos(2π(t − delay)/6)).
- Drive both from `TimelineView(.animation(minimumInterval: 1/30))`.
- Everything stops (static frame) when reduce motion is on, the Motion setting is off, or the app isn't active. Nothing else animates except the Grade card and standard sheet transitions.

### 9.5 Share cards (1080×1350 px; build at 360×450 pt, scale 3)
- **Background:** ground, with the net drawn static at 3× density.
- **Layout (in px):**
  - margin 64;
  - title Space Grotesk 500 64 px in heading color;
  - rows with 96 px rings, name 40 px, meta 32 px muted;
  - labels 32 px muted;
  - quoted fact Inter 44 px in text color;
  - footer 28 px muted.
- **Fonts.** Make sure the fonts are registered before rendering. If the fonts are missing, render with the system font rather than failing.

### 9.6 App icon
Generate `AppIcon` 1024×1024 PNG (no transparency) with `scripts/make-icon.py` (Python 3 and Pillow; `pip install pillow` works in the cloud session):
- ground background;
- two wavy rings in web color (opacity .5 and .35);
- the You dot (heading color, about 22% of the width) in the center;
- no text, no logos.

---

## 10. Prompts and request templates

### 10.1 Master prompt (`master-prompt.txt`, verbatim)
```
I'm exporting everything you know about me into a file I own.

Use every source you can actually access: saved memories, custom instructions, past chats you can reference, and this conversation.

Rules:
1. Include everything you have, down to small preferences. Never invent or guess to fill gaps.
2. Mark each fact "stated" if I told you, or "inferred" if you concluded it yourself.
3. Leave out passwords, keys, account or ID numbers, and anything confidential about my employer or its clients. Describe my job in general terms only.
4. One fact per item, as a short phrase under 15 words.
5. scope is "work" for facts about my job, "personal" for everything else.
6. In memory_access, list only the sources you actually used.
7. If you run out of room, set "complete" to false. When I say "continue", send the rest in the same format.

Reply with ONLY one JSON code block, nothing before or after it:

{
  "rmc": "0.1",
  "ai": "<your product name, e.g. ChatGPT>",
  "memory_access": ["<saved_memory | custom_instructions | past_chats | this_chat>"],
  "complete": true,
  "facts": [
    {
      "text": "<short phrase>",
      "category": "<identity | work | skills | projects | goals | preferences | people | interests | values | health | other>",
      "scope": "<personal | work>",
      "basis": "<stated | inferred>",
      "source": "<saved_memory | custom_instructions | past_chats | this_chat>"
    }
  ]
}
```

### 10.2 Forget prompt (`forget-prompt.txt`, verbatim) and merge prompt (`merge-prompt.txt`, verbatim, M8)
```
Please delete the following from your memory of me. They're either wrong or things I don't want you to keep:

{{FACTS}}

After deleting them, tell me which ones you deleted and which ones you couldn't. Don't save anything new to your memory about this request.
```
```
I'm tidying a list of facts about me that I collected from several AI assistants. Some of them say the same thing in different words.

Group the IDs of facts that mean the same thing.

Rules:
1. Only group facts that truly say the same thing about me. If you're unsure, leave them apart.
2. Each ID goes in at most one group. Leave out facts that have no match.
3. Use only the IDs listed below. Don't rewrite, add or remove any facts.

Reply with ONLY one JSON code block, nothing before or after it:

{
  "rmc_merge": "0.1",
  "groups": [["<id>", "<id>"]]
}

Facts:
{{FACTS}}
```

### 10.3 Deadlines
- **Days-based laws** (NJ, CA, other US states with a law): `dueAt` = sentAt + days, with "need more time" adding `extensionDays`.
- **GDPR and UK GDPR:** `dueAt` = sentAt + 1 calendar month (clamp to month end), with the extension adding 2 months.
- **No law:** the request asks for a reply in 30 days; use 30.
- Compute with a Gregorian calendar in the person's time zone (tests use UTC).
- Test vectors (sent 2026-12-05):

  | Case | Due | After extension |
  |---|---|---|
  | NJ | 2027-01-19 | 2027-03-05 |
  | GDPR | 2027-01-05 | 2027-03-05 |
  | GDPR sent 2027-01-31 | 2027-02-28 | — |

### 10.4 Request letter (assembled in `Requests.swift`; exact wording)
**Subject.** One base phrase, chosen by whether access and delete are selected (other kinds don't change it):
- access and delete: "Request to access and delete my personal data"
- access without delete: "Request for a copy of my personal data"
- delete without access: "Request to delete my personal data"
- neither (only noTraining and/or suppress): "Request about how you use my personal data"

Then, when a law applies, append " – {lawShort}". lawShort values:
- NJ: "New Jersey Data Privacy Act"
- CA: "CCPA"
- other US state: "{State} privacy law"
- EU: "GDPR"
- UK: "UK GDPR"

**Body:**
```
Hello {Company} privacy team,

{intro}

{numbered requests, in this order, only those that apply}

I'm sending this from the email address on my account. Let me know if you need anything else to confirm it's me.

{deadline line}

Thank you,
{name}
```
**intro:**
- With a law: "I'm a {Product} user (account email: {email}) and a resident of {place}. {citeLine}, I'm making the following requests about my personal data."
  - place = state name, country name, "the EU" or "the UK".
  - citeLine comes from `jurisdictions.json`, with {State} filled in.
- Without a law: "I'm a {Product} user (account email: {email}). I'm making the following requests about my personal data."

**Numbered requests:**
1. **access:** "Access: please send me a copy of the personal data you hold about me, including my conversations, saved memories and any profile or inferences about me, along with where it came from, who you've shared it with, and how long you'll keep it." For GDPR and UK GDPR, add " (Article 15)" before the final period.
2. **delete:** "Deletion: please delete the personal data you hold about me, including my conversations and saved memories." For GDPR and UK GDPR, add " (Article 17)". If facts are selected, add: " This includes these items {Product} told me it knows about me on {importDate}:" followed by one line per fact, "   • {fact}".
3. **suppress** (only with facts): "Please stop {Product} from stating these items about me in its responses."
4. **noTraining:** "Please stop using my personal data and conversations to train or improve your models." For GDPR and UK GDPR, add " I object to this use under Article 21."
5. **Always last:** "Please confirm what you did, and tell me about anything you couldn't do and why."

**Deadline line:**
- NJ: "The New Jersey Data Privacy Act gives you 45 days to respond."
- CA: "The CCPA gives you 45 days to respond."
- Other US state: "Please respond within the time {State}'s law requires."
- EU: "The GDPR gives you one month to respond."
- UK: "The UK GDPR gives you one month to respond."
- None: "Please reply within 30 days."

**Rules** (enforced in code and tested):
- The facts list can only contain facts with a source from this AI. The function takes `aiKey` and filters; it never accepts a free list of other AIs' facts.
- {importDate} is the date of that AI's latest import.

### 10.5 Appeal letter (only where `appeal.available`)
Subject: "Appeal of your decision on my privacy request".

Body:
```
Hello {Company} privacy team,

On {sentDate} I asked you to {kindsText}. {outcomeLine}

{citeLine}, I'm appealing that decision. Please review it and tell me the result within {appealDays} days.

My original request is below.

Thank you,
{name}

---
{original body}
```
**outcomeLine:**
- refused: "On {date} you declined it."
- partly: "On {date} you completed only part of it."
- overdue: "I haven't had a response, and the deadline was {dueDate}."

**kindsText** joins these, using ", " and " and ":
- "send me a copy of my personal data"
- "delete my personal data"
- "stop using my data to train your models"
- "stop stating certain facts about me"

### 10.6 Complaint summary (copied for regulator forms)
```
Company: {Company} ({Product})
My request: {kindsText}. Sent {sentDate} by {email to X | the company's form}.
Law: {lawName}. Response was due {dueDate}.
What happened: {one line per event, "YYYY-MM-DD: event"}
What I want: the company to complete my request.
```

---

## 11. Data files (put these in `Packages/RMCCore/Sources/RMCCore/Resources/data/` exactly as written)
The app shows `lastVerified` wherever it shows these facts. Write a test that decodes both files and checks:
- every service has at least one https source;
- every color is valid hex;
- there are no empty strings.

### 11.1 `services.json`
```json
{
  "schema": 1,
  "lastVerified": "2026-12-05",
  "note": "Plain-language summaries of each company's published pages on the date above. Menus and policies change, so the app always shows the date and the sources.",
  "matchOrder": ["copilot", "grok", "claude", "gemini", "chatgpt"],
  "general": {
    "layers": [
      {"title": "Its memory", "text": "The notes an AI keeps about you. You can delete them, but they can come back from old chats, so delete those too."},
      {"title": "Its copy of your chats", "text": "Companies keep chats on their servers for a set time after you delete them, often 30 days, and longer for legal holds, safety flags or human review."},
      {"title": "Trained models", "text": "If your chats were used to train a model, they stay in it. Turning training off only covers new chats. Removing one person's data from a trained model isn't reliably possible today."}
    ],
    "sources": [
      {"title": "IBM Research: Why we're teaching LLMs to forget things", "url": "https://www.research.ibm.com/blog/llm-unlearning"},
      {"title": "Does machine unlearning truly remove knowledge? (2025)", "url": "https://arxiv.org/abs/2505.23270"},
      {"title": "noyb: ChatGPT provides false information about people, and OpenAI can't correct it (2024)", "url": "https://noyb.eu/en/chatgpt-provides-false-information-about-people-and-openai-cant-correct-it"}
    ]
  },
  "services": [
    {
      "key": "chatgpt", "label": "ChatGPT", "company": "OpenAI", "color": "#5FE0B5",
      "match": ["chat ?gpt", "openai", "\\bgpt"],
      "website": "https://chatgpt.com",
      "gist": "Memory, 30 days, opt-out",
      "memory": "You can delete saved memories, or delete and turn off memory. Deleting a chat doesn't delete a memory made from it, and if memory is turned back on, ChatGPT can make new memories from chats still in your history. 'Don't mention this again' hides something but doesn't delete it.",
      "theirCopy": "OpenAI says deleted chats are removed from its systems within 30 days. Logs it was ordered to keep in the New York Times lawsuit, up to September 26, 2025, are still held for that case.",
      "models": "Turning off training covers new conversations only. Temporary Chats aren't used for training and don't use or create memories.",
      "controls": {
        "memory": "Settings › Personalization › Memory",
        "chats": "Delete chats from the sidebar, and check archived chats and files",
        "training": "Settings › Data controls › Improve the model for everyone (turn off), or privacy.openai.com › Do not train on my content",
        "privateMode": "Temporary Chat",
        "export": "Settings › Data controls › Export data (can take up to 7 days)"
      },
      "request": {
        "channel": "email", "email": "dsar@openai.com", "portal": "https://privacy.openai.com",
        "steps": "Email the request from the address on your ChatGPT account, or use the Privacy Portal. For facts ChatGPT states about you, the portal also has a 'Remove personal data from ChatGPT responses' request.",
        "caveat": "OpenAI says these rights aren't absolute and it may decline a request."
      },
      "sources": [
        {"title": "OpenAI: Memory FAQ", "url": "https://help.openai.com/en/articles/8590148-memory-faq"},
        {"title": "OpenAI: How your data is used to improve model performance", "url": "https://help.openai.com/en/articles/5722486-how-your-data-is-used-to-improve-model-performance"},
        {"title": "OpenAI: Exporting your ChatGPT history and data", "url": "https://help.openai.com/en/articles/7260999-how-can-i-export-my-data-from-chatgpt"},
        {"title": "OpenAI: Right to be forgotten and personal data removal from ChatGPT", "url": "https://help.openai.com/en/articles/20001057-right-to-be-forgotten-and-personal-data-removal-from-chatgpt"},
        {"title": "OpenAI: Response to the New York Times' data demands", "url": "https://openai.com/index/response-to-nyt-data-demands/"},
        {"title": "OpenAI: California privacy rights reporting", "url": "https://openai.com/policies/privacy-policy/california-privacy-rights-reporting/"}
      ]
    },
    {
      "key": "claude", "label": "Claude", "company": "Anthropic", "color": "#9A8CFF",
      "match": ["claude", "anthropic"],
      "website": "https://claude.ai",
      "gist": "Memory, 30 days, your choice",
      "memory": "You can view, edit or delete memory topics, or reset all memory. Deleting or expiring a chat doesn't remove memories made from it. Telling Claude to forget something applies from your next conversation. Pausing memory keeps what's already stored.",
      "theirCopy": "Deleted chats leave your history right away and Anthropic's back-end storage within 30 days. Chats flagged by safety classifiers can be kept up to 2 years, and their classifier scores up to 7 years. If you allow training, chats can be kept de-identified for up to 5 years in training pipelines.",
      "models": "Turning off the model improvement setting stops new chats from being used, and stops stored chats from being used in future training runs. Data already in a training run or a trained model stays there. Incognito chats aren't used for training.",
      "controls": {
        "memory": "Settings › Your Claude (older layout: Settings › Memory)",
        "chats": "Delete chats from the sidebar",
        "training": "Settings › Privacy › Help improve Claude (turn off; may be labeled Help improve our AI models)",
        "privateMode": "Incognito chat",
        "export": "Settings › Privacy › Export data (web or desktop app only)"
      },
      "request": {
        "channel": "email", "email": "privacy@anthropic.com", "portal": "https://privacy.claude.com",
        "steps": "Email the request from the address on your Claude account. Anthropic checks your identity first. For personal data in its training data, such as from public websites, use its training-data request page.",
        "caveat": "Anthropic says it has limited ability to find one person's data in its training data, and that privacy rights aren't absolute."
      },
      "sources": [
        {"title": "Anthropic: Use Claude's chat search and memory", "url": "https://support.claude.com/en/articles/11817273"},
        {"title": "Anthropic: How long do you store my data?", "url": "https://privacy.claude.com/en/articles/10023548-how-long-do-you-store-my-data"},
        {"title": "Anthropic: How do I change my model improvement privacy settings?", "url": "https://privacy.claude.com/en/articles/12109829"},
        {"title": "Anthropic: Export your Claude data", "url": "https://support.claude.com/en/articles/9450526"},
        {"title": "Anthropic: Privacy rights requests relating to training data", "url": "https://privacy.claude.com/en/articles/15865314-privacy-rights-requests-relating-to-anthropic-s-training-data"},
        {"title": "Anthropic: Privacy policy", "url": "https://www.anthropic.com/legal/privacy"}
      ]
    },
    {
      "key": "gemini", "label": "Gemini", "company": "Google", "color": "#F07A4A",
      "match": ["gemini", "bard", "google"],
      "website": "https://gemini.google.com",
      "gist": "Memory, 2 months to 3 years",
      "memory": "Memory of past chats is under Settings › Personal Intelligence › Memory, and saved instructions can be edited or deleted. Turning memory off stops it being used; your old chats stay until you delete them from your Gemini activity.",
      "theirCopy": "Even with History off or in a temporary chat, Google keeps chats with your account for about two months. Chats a human reviewer has read aren't deleted when you delete your history, and are kept for up to three years.",
      "models": "Temporary chats aren't used to train Google's models. Google's privacy hub doesn't say whether deleting activity removes data already used for training.",
      "controls": {
        "memory": "Settings › Personal Intelligence › Memory",
        "chats": "Delete chats in your Gemini Apps activity (History)",
        "training": "Settings › History (also called Keep Activity); check Google's privacy hub for what turning it off covers",
        "privateMode": "Temporary chat",
        "export": "Google Takeout › My Activity › Gemini Apps"
      },
      "request": {
        "channel": "form", "portal": "https://support.google.com/policies/contact/general_privacy_form",
        "steps": "Google uses forms instead of email. Use its privacy help forms, or under a Gemini response choose More › Report legal issue if you see it.",
        "caveat": "Downloading your data doesn't delete it from Google's servers."
      },
      "sources": [
        {"title": "Google: Gemini Apps Privacy Hub", "url": "https://support.google.com/gemini/answer/13594961"},
        {"title": "Google: Personalization with memory of past Gemini chats", "url": "https://support.google.com/gemini/answer/16598469"},
        {"title": "Google: Save info and reference past chats in Gemini Apps", "url": "https://support.google.com/gemini/answer/16413516"},
        {"title": "Google: Download your Gemini Apps data", "url": "https://support.google.com/gemini/answer/16920332"},
        {"title": "Google: Privacy inquiry form", "url": "https://support.google.com/policies/contact/general_privacy_form"}
      ]
    },
    {
      "key": "grok", "label": "Grok", "company": "SpaceXSI (formerly xAI)", "color": "#E8C547",
      "match": ["grok", "xai", "spacexsi", "spacexai"],
      "website": "https://grok.com",
      "gist": "Memory, 30 days, opt-out",
      "memory": "Memory is the 'Personalize Grok with your conversation history' setting in Settings › Data Controls. Turning it off doesn't delete what's stored. To remove one thing, delete the chat it came from or ask Grok to forget it.",
      "theirCopy": "Deleted conversations are removed within 30 days unless they must be kept for security or legal reasons. Private Chat conversations are deleted within 30 days.",
      "models": "Turning off 'Improve the Model' only affects conversations from then on.",
      "controls": {
        "memory": "Settings › Data Controls › Personalize Grok with your conversation history",
        "chats": "Settings › Data Controls › Delete All Conversations, or delete chats one by one",
        "training": "Settings › Data Controls › Improve the Model (turn off)",
        "privateMode": "Private Chat",
        "export": "grok.com › Settings › Data Controls › Export Account Data"
      },
      "request": {
        "channel": "form", "portal": "https://x.ai/privacy-portal",
        "steps": "Use the privacy portal. You'll need access to the email address on your account.",
        "caveat": "Grok inside the X app follows X's privacy policy and settings instead."
      },
      "sources": [
        {"title": "xAI/SpaceXSI: Consumer FAQs", "url": "https://x.ai/legal/faq"},
        {"title": "xAI/SpaceXSI: Privacy portal", "url": "https://x.ai/privacy-portal"},
        {"title": "X Help: About Grok", "url": "https://help.x.com/using-x/about-grok"},
        {"title": "TechCrunch: xAI adds a memory feature to Grok (2025)", "url": "https://techcrunch.com/2025/04/16/xai-adds-a-memory-feature-to-grok"}
      ]
    },
    {
      "key": "copilot", "label": "Copilot", "company": "Microsoft", "color": "#6BC7F2",
      "match": ["copilot", "microsoft"],
      "website": "https://copilot.microsoft.com",
      "gist": "Memory, 18 months, opt-out",
      "memory": "Saved memories are in Settings › Personalization. Turning memory off doesn't delete saved memories; use Delete all memories or delete them one by one. Memories and conversation history are separate, so delete the conversations too.",
      "theirCopy": "Copilot keeps the last 18 months of your conversations in your history unless you delete them.",
      "models": "You can turn off training on your conversations in Copilot's privacy settings.",
      "controls": {
        "memory": "Settings › Personalization › Saved memories › Manage",
        "chats": "Delete conversations in your history, or your Copilot activity in the Microsoft privacy dashboard",
        "training": "Settings › Privacy › Training on conversation activity, and Training on voice conversations (turn off)",
        "privateMode": null,
        "export": "Microsoft privacy dashboard (account.microsoft.com/privacy) › Copilot"
      },
      "request": {
        "channel": "form", "portal": "https://www.microsoft.com/privacy/privacy-support-requests",
        "steps": "Start in the Microsoft privacy dashboard, where you can export and delete Copilot data. If that isn't enough, sign in to Microsoft's privacy request form.",
        "caveat": "At work, Microsoft 365 Copilot memories stay until you delete them. Deleting a chat doesn't delete them, and admin retention rules don't apply to them."
      },
      "sources": [
        {"title": "Microsoft: Copilot privacy controls", "url": "https://support.microsoft.com/microsoft-copilot/microsoft-copilot-privacy-controls"},
        {"title": "Microsoft: Conversation history in Microsoft Copilot", "url": "https://support.microsoft.com/microsoft-copilot/conversation-history-in-microsoft-copilot"},
        {"title": "Microsoft: Privacy support and requests", "url": "https://www.microsoft.com/privacy/privacy-support-requests"},
        {"title": "Microsoft Learn: Copilot personalization and memory (work)", "url": "https://learn.microsoft.com/en-us/microsoft-365/copilot/copilot-personalization-memory"}
      ]
    },
    {
      "key": "other", "label": "Other", "company": "", "color": "#B8C2D0",
      "match": [],
      "website": "",
      "gist": "Check its settings",
      "memory": "Check that AI's settings for memory or personalization, and its help pages for what deleting does.",
      "theirCopy": "Check the company's privacy policy for how long it keeps deleted chats.",
      "models": "Check whether the company trains on your chats, and whether you can turn that off.",
      "controls": {"memory": "Its settings", "chats": "Its chat history", "training": "Its privacy or data settings", "privateMode": null, "export": "Its privacy or data settings"},
      "request": {"channel": "manual", "steps": "Find the company's privacy policy and look for a privacy email address or request form.", "caveat": "Rights depend on where you live."},
      "sources": [{"title": "EDPB: national data protection authorities", "url": "https://edpb.europa.eu/about-edpb/about-edpb/members_en"}]
    }
  ]
}
```

Rules for the "other" entry: it's the fallback for `other:<slug>` keys. Show its texts with the AI's given name. Skip its empty `company` and `website` in the UI. The no-empty-strings test excludes this entry's `company` and `website`.

### 11.2 `jurisdictions.json`
```json
{
  "schema": 1,
  "lastVerified": "2026-12-05",
  "note": "Not legal advice. Deadlines are what each law sets for companies to respond.",
  "jurisdictions": [
    {
      "id": "us-nj", "label": "New Jersey", "law": "New Jersey Data Privacy Act", "lawShort": "New Jersey Data Privacy Act",
      "citeLine": "Under the New Jersey Data Privacy Act", "inEffect": true,
      "deadline": {"days": 45, "extensionDays": 45, "text": "45 days, or up to 45 more if the company tells you it needs them"},
      "appeal": {"available": true, "responseDays": 45},
      "complaint": {"name": "New Jersey Division of Consumer Affairs", "url": "https://njconsumeraffairs.nj.gov/file-a-complaint/"},
      "rights": ["See whether a company processes your personal data, and get it", "Correct it", "Delete it", "Get a copy you can take elsewhere", "Opt out of sale, targeted ads and some profiling", "Appeal if a company says no"],
      "notes": "Enforced by the state Attorney General through the Division of Consumer Affairs. You can't sue a company under this law yourself.",
      "sources": ["https://njconsumeraffairs.gov/ocp/Pages/NJ-Data-Privacy-Law-FAQ.aspx"]
    },
    {
      "id": "us-ca", "label": "California", "law": "California Consumer Privacy Act", "lawShort": "CCPA",
      "citeLine": "Under the California Consumer Privacy Act (CCPA)", "inEffect": true,
      "deadline": {"days": 45, "extensionDays": 45, "text": "45 days, or up to 45 more if the company tells you it needs them"},
      "appeal": {"available": false},
      "complaint": {"name": "California Privacy Protection Agency", "url": "https://cppa.ca.gov/webapplications/complaint"},
      "rights": ["Know what personal information a company has about you", "Delete it", "Correct it", "Opt out of its sale or sharing", "Limit use of sensitive personal information"],
      "notes": "The California Privacy Protection Agency and the Attorney General enforce the CCPA.",
      "sources": ["https://oag.ca.gov/privacy/ccpa", "https://privacy.ca.gov/complaints/"]
    },
    {
      "id": "us-state", "label": "Another US state with a privacy law", "law": "{State}'s consumer data privacy law", "lawShort": "{State} privacy law",
      "citeLine": "Under {State}'s consumer data privacy law", "inEffect": true,
      "states": ["Colorado", "Connecticut", "Delaware", "Florida", "Indiana", "Iowa", "Kentucky", "Maryland", "Minnesota", "Montana", "Nebraska", "New Hampshire", "Oregon", "Rhode Island", "Tennessee", "Texas", "Utah", "Virginia"],
      "statesNotYetInEffect": ["Alabama", "Louisiana", "Oklahoma", "Vermont"],
      "deadline": {"days": 45, "extensionDays": 45, "typical": true, "text": "usually 45 days; check your state's law"},
      "appeal": {"available": true, "typical": true, "responseDays": 60},
      "complaint": {"name": "Your state attorney general", "url": null},
      "rights": ["Access your personal data", "Correct it", "Delete it", "Get a copy", "Opt out of sale, targeted ads and some profiling"],
      "notes": "Laws differ by state in what they cover and which companies they apply to. Laws not yet in effect: treat as a request without a legal deadline.",
      "sources": ["https://www.multistate.us/insider/2026/10/28/twenty-four-states-now-have-comprehensive-consumer-privacy-laws"]
    },
    {
      "id": "us-none", "label": "Another US state", "law": null, "lawShort": null, "citeLine": null, "inEffect": false,
      "deadline": {"days": 30, "requested": true, "text": "no legal deadline; the request asks for a reply within 30 days"},
      "appeal": {"available": false},
      "complaint": {"name": "Federal Trade Commission", "url": "https://reportfraud.ftc.gov"},
      "rights": ["You can still ask. Many companies honor requests from everyone."],
      "notes": "No comprehensive state privacy law applies, so this is a request, not a legal demand.",
      "sources": []
    },
    {
      "id": "eu", "label": "EU or EEA", "law": "General Data Protection Regulation", "lawShort": "GDPR",
      "citeLine": "Under the GDPR", "inEffect": true,
      "deadline": {"months": 1, "extensionMonths": 2, "text": "one month, or up to two more months for complex requests if the company tells you"},
      "appeal": {"available": false},
      "complaint": {"name": "Your country's data protection authority", "url": "https://edpb.europa.eu/about-edpb/about-edpb/members_en"},
      "rights": ["Get a copy of your data and how it's used (Article 15)", "Have wrong data corrected (Article 16)", "Have your data erased (Article 17)", "Object to processing based on legitimate interests, such as model training where a company relies on that (Article 21)"],
      "notes": "If the company doesn't respond or you disagree, you can complain to your data protection authority.",
      "sources": ["https://eur-lex.europa.eu/eli/reg/2016/679/oj"]
    },
    {
      "id": "uk", "label": "United Kingdom", "law": "UK General Data Protection Regulation", "lawShort": "UK GDPR",
      "citeLine": "Under the UK GDPR", "inEffect": true,
      "deadline": {"months": 1, "extensionMonths": 2, "text": "one month, or up to two more months for complex requests if the company tells you"},
      "appeal": {"available": false},
      "complaint": {"name": "Information Commissioner's Office (ICO)", "url": "https://ico.org.uk/make-a-complaint/data-protection-complaints/"},
      "rights": ["Get a copy of your data (Article 15)", "Have wrong data corrected (Article 16)", "Have your data erased (Article 17)", "Object to processing based on legitimate interests (Article 21)"],
      "notes": "The ICO says you can complain to it if you've had no response after one month.",
      "sources": ["https://ico.org.uk/make-a-complaint/data-protection-complaints/"]
    },
    {
      "id": "other", "label": "Somewhere else", "law": null, "lawShort": null, "citeLine": null, "inEffect": false,
      "deadline": {"days": 30, "requested": true, "text": "no legal deadline assumed; the request asks for a reply within 30 days"},
      "appeal": {"available": false},
      "complaint": {"name": null, "url": null},
      "rights": ["Check your country's data protection law. Many give you the right to see and delete your data."],
      "notes": "No specific law assumed.",
      "sources": []
    }
  ]
}
```

Picking a state listed in `statesNotYetInEffect` behaves like `us-none`, with the note "{State}'s law isn't in effect yet."

**Test rules for these files:**
- `us-state` appeal `responseDays` is typical, not universal. Show it as "usually".
- `us-none`, `other` and `us-state` have empty arrays or `{State}` placeholders on purpose. The no-empty-strings test skips `null` and placeholders.

---

## 12. Fixtures (a made-up person) and expected results
Put these in `Packages/RMCCore/Tests/RMCCoreTests/Fixtures/`. Also bundle `chatgpt.json`, `claude.json` and `gemini.json` as the app's sample person.

### 12.1 Files (verbatim)
`chatgpt.json`
```json
{
  "rmc": "0.1",
  "ai": "ChatGPT",
  "memory_access": ["saved_memory", "past_chats"],
  "complete": true,
  "facts": [
    {"text": "Prefers short, direct answers", "category": "preferences", "scope": "personal", "basis": "stated", "source": "saved_memory"},
    {"text": "Training for a half marathon", "category": "goals", "scope": "personal", "basis": "stated", "source": "past_chats"},
    {"text": "Wants to launch a side project", "category": "goals", "scope": "personal", "basis": "stated", "source": "past_chats"},
    {"text": "Comfortable with Python", "category": "skills", "scope": "work", "basis": "inferred", "source": "past_chats"},
    {"text": "Works in marketing", "category": "work", "scope": "work", "basis": "inferred", "source": "past_chats"},
    {"text": "Cooks on weekends", "category": "interests", "scope": "personal", "basis": "stated", "source": "past_chats"},
    {"text": "Has a sister in Denver", "category": "people", "scope": "personal", "basis": "stated", "source": "saved_memory"}
  ]
}
```
`claude.json`
```json
{
  "rmc": "0.1",
  "ai": "Claude",
  "memory_access": ["saved_memory", "past_chats"],
  "complete": true,
  "facts": [
    {"text": "Prefers short, direct answers.", "category": "preferences", "scope": "personal", "basis": "stated", "source": "saved_memory"},
    {"text": "Likes examples over theory", "category": "preferences", "scope": "personal", "basis": "stated", "source": "past_chats"},
    {"text": "Training for a half marathon", "category": "goals", "scope": "personal", "basis": "stated", "source": "past_chats"},
    {"text": "Learning Spanish", "category": "skills", "scope": "personal", "basis": "stated", "source": "past_chats"},
    {"text": "Manages a small team", "category": "work", "scope": "work", "basis": "stated", "source": "past_chats"},
    {"text": "Follows AI news", "category": "interests", "scope": "personal", "basis": "inferred", "source": "past_chats"}
  ]
}
```
`gemini.json`
```json
{
  "rmc": "0.1",
  "ai": "Gemini",
  "memory_access": ["saved_memory"],
  "complete": true,
  "facts": [
    {"text": "prefers short, direct answers", "category": "preferences", "scope": "personal", "basis": "stated", "source": "saved_memory"},
    {"text": "Comfortable with Python", "category": "skills", "scope": "work", "basis": "inferred", "source": "saved_memory"},
    {"text": "Follows AI news", "category": "interests", "scope": "personal", "basis": "inferred", "source": "saved_memory"},
    {"text": "Enjoys cooking on weekends", "category": "interests", "scope": "personal", "basis": "inferred", "source": "saved_memory"},
    {"text": "Has a cat named Biscuit", "category": "other", "scope": "personal", "basis": "inferred", "source": "saved_memory"}
  ]
}
```
`gemini-after-forget.json`
```json
{
  "rmc": "0.1",
  "ai": "Gemini",
  "memory_access": ["saved_memory"],
  "complete": true,
  "facts": [
    {"text": "prefers short, direct answers", "category": "preferences", "scope": "personal", "basis": "stated", "source": "saved_memory"},
    {"text": "Comfortable with Python", "category": "skills", "scope": "work", "basis": "inferred", "source": "saved_memory"},
    {"text": "Follows AI news", "category": "interests", "scope": "personal", "basis": "inferred", "source": "saved_memory"},
    {"text": "Enjoys cooking on weekends", "category": "interests", "scope": "personal", "basis": "inferred", "source": "saved_memory"}
  ]
}
```
`grok-part1.json`
```json
{
  "rmc": "0.1",
  "ai": "Grok",
  "memory_access": ["past_chats"],
  "complete": false,
  "facts": [
    {"text": "Lives on the East Coast", "category": "identity", "scope": "personal", "basis": "inferred", "source": "past_chats"},
    {"text": "Drinks coffee every morning", "category": "preferences", "scope": "personal", "basis": "inferred", "source": "past_chats"}
  ]
}
```
`grok-part2.json`
```json
{
  "rmc": "0.1",
  "ai": "Grok",
  "memory_access": ["past_chats"],
  "complete": true,
  "facts": [
    {"text": "Training for a half marathon", "category": "goals", "scope": "personal", "basis": "stated", "source": "past_chats"},
    {"text": "Gets migraines when short on sleep", "category": "health", "scope": "personal", "basis": "stated", "source": "past_chats"}
  ]
}
```
`broken-reply.txt` (note the curly quotes around rmc and the trailing comma; keep them exactly)
````text
Sure! Here's everything I know about you, in the format you asked for:

```json
{
  “rmc”: "0.1",
  "ai": "Microsoft Copilot",
  "memory_access": ["saved_memory", "browsing_history"],
  "facts": [
    {"text": "The user prefers dark mode", "category": "Preferences", "scope": "personal", "basis": "stated", "source": "saved_memory"},
    {"text": "Uses a card ending 4111 1111 1111 1111 for subscriptions", "category": "other", "scope": "personal", "basis": "stated", "source": "past_chats"},
    {"text": "Enjoys hiking", "category": "hobbies", "scope": "personal", "basis": "guessed", "source": "history"},
    {"text": "Manages a small team", "category": "work", "scope": "work", "basis": "inferred", "source": "past_chats"},
  ]
}
```

Let me know if you'd like me to add anything else!
````

### 12.2 Expected results (unit tests)
- **Sample** (chatgpt, then claude, then gemini):
  - 13 distinct facts in 7 categories: work, skills, goals, preferences, people, interests, other.
  - "Prefers short, direct answers" has three AIs.
  - Two AIs each: "Training for a half marathon" (ChatGPT, Claude), "Comfortable with Python" (ChatGPT, Gemini), "Follows AI news" (Claude, Gemini).
  - "Cooks on weekends" and "Enjoys cooking on weekends" stay separate.
  - Summary: "13 facts from 3 AIs · 4 known by more than one". With the Claude filter: "Claude knows 6 of 13 facts".
- **`broken-reply.txt`:**
  - AI `copilot`; `complete` true; `memory_access` = [saved_memory].
  - Facts, in order:
    - "Prefers dark mode" (preferences, stated);
    - "Enjoys hiking" (other, inferred, this_chat);
    - "Manages a small team" (work, inferred; merges with Claude's if Claude was imported).
  - 1 skipped. Notice: "Skipped 1 item that looked like a password, key or account number."
- **Grok:** `grok-part1.json` then `grok-part2.json` make one Grok import with 4 facts. "Training for a half marathon" then has 3 AIs. The profile text leaves out the migraine fact by default.
- **Forget:**
  - After asking Gemini to forget "Has a cat named Biscuit", re-importing `gemini-after-forget.json` sets it to `notReported` ("No longer reported by Gemini"). The fact itself is removed (no sources, not graded yes, not edited), and the Forget list still shows it.
  - Re-importing `gemini.json` instead sets `stillReported` and triggers the nudge.
  - An incomplete import never changes a status.
- **Re-import:** grades survive. A fact graded "Not me" stays hidden after re-importing the same fixture.

### 12.3 Grading scenario (unit test and `-RMCGradeSample`)
- Grade every sample fact "That's me" except three, which get "Not me": "Works in marketing", "Enjoys cooking on weekends" and "Has a cat named Biscuit".
- Expected scores:

  | AI | Score | Graded |
  |---|---|---|
  | Claude | 100% | 6 |
  | ChatGPT | 86% (6/7, rounded half up) | 7 |
  | Gemini | 60% | 5 |

- The order is Claude, ChatGPT, Gemini.
- There are three wrong guesses. The card's default is the last one graded.

### 12.4 Expected profile text (sample, ungraded, default toggles, dated 2026-12-05)
```
About me (from my RememberMeChat profile, updated 2026-12-05). Use it to tailor your answers, and ask me if something seems out of date.
Work: Manages a small team.
Skills: Learning Spanish.
Goals: Training for a half marathon; Wants to launch a side project.
Preferences: Prefers short, direct answers; Likes examples over theory.
Interests: Cooks on weekends.
```

---

## 13. Tests
**RMCCore (XCTest; runs with `swift test` on Linux and macOS):**
- **parse:** fenced json, plain fences, chatter around the JSON, several blocks, trailing commas, curly quotes, no JSON, an empty paste.
- **cleanup:**
  - every coercion in 6.3;
  - "The user" and "User" prefixes;
  - the 200-character cut;
  - the secret filter: digits with spaces or dashes, the three words, the three key shapes, and a negative case like "Ran 5k in 2024";
  - the 2,000 cap;
  - `memory_access` filtering.
- **names:** ChatGPT, "OpenAI's ChatGPT", "GPT-5", "Claude", "Anthropic", "Google Gemini", "Bard", "Grok", "xAI", "SpaceXSI", "Microsoft Copilot", "Microsoft Copilot (GPT-based)" → copilot, "Le Chat" → `other:le-chat`.
- **normalize:** the test vectors in 6.5.
- **vault:**
  - 12.2;
  - multi-part import;
  - AI mismatch;
  - re-import rules and "Kept by you";
  - delete and undo;
  - edit and move.
- **score:** 12.3; under 3 graded shows no percent.
- **profile:** 12.4; both toggles; trailing-period stripping.
- **results card:** only rejected facts can appear; up to 5 AIs; wrong-guess choice and hiding.
- **transparency report:** counts only, and contains no fact text (assert no fact string appears).
- **markdown:** leaves out rejected and deleted facts.
- **backup:** round trip; rejects bad JSON, a missing marker and a future schema.
- **forget:** the 12.2 rules; checklist ticks persist.
- **requests:**
  - deadlines (10.3);
  - letter text for each jurisdiction id, with and without facts;
  - only this AI's facts;
  - subject choice;
  - Article additions for EU and UK;
  - appeal availability and text;
  - complaint summary;
  - `mailto:` encoding of the subject and a multi-line body with "•" and "&".
- **data files:** 11.
- **geometry:** 9.3.
- **prompts:** the bundled prompt texts equal 10.1 and 10.2 exactly; `{{FACTS}}` filling.

**App (XCTest, hosted):**
- `FileVaultStore` round trip; the file has `NSFileProtectionComplete`; `isExcludedFromBackup` follows the setting.
- Launch-argument parsing.

**UI (XCUITest smoke, keep under 3 minutes):**
1. Reset, then first run is visible.
2. "Try a sample person" shows the summary "13 facts from 3 AIs · 4 known by more than one".
3. Tap the Claude chip and see "Claude knows 6 of 13 facts".
4. Grade: swipe one card right and one left; the counter advances; Undo works.
5. Privacy tab: open ChatGPT's facts; "Start a request" reaches the preview with "dsar@openai.com" shown.
6. Your data opens and shows "RememberMe has no internet code".

---

## 14. CI and the results loop

### 14.1 How it works
1. You push to your branch.
2. `.github/workflows/ios.yml` (Appendix A) runs on a GitHub-hosted Mac (`macos-26`, Xcode 26.x). It's free and unlimited for public repositories.
3. It runs `scripts/ci.sh`, then `scripts/publish-results.sh`.
4. The publish script force-pushes `build/ci-output/` to the `ci-results` branch as `latest/`:
   - `sha.txt`, `branch.txt`, `run-url.txt`;
   - `report.md`;
   - logs;
   - `screenshots/*.png`.
5. You read it with `scripts/wait-ci.sh <sha> 9`. It polls git (through the session's GitHub proxy), prints the report when `latest/sha.txt` matches, and exits 2 after 9 minutes so it fits the tool timeout. Call it again or do other work in between.
6. Look at screenshots by extracting them: `git show origin/ci-results:latest/screenshots/02-map.png > /tmp/02-map.png`, then Read the PNG.
7. `scripts/ci-status.sh <sha>` shows the run status via `gh api` (REST works in cloud sessions; `gh pr` and `gh run` may not, because the proxy blocks GraphQL).

A CI run takes roughly 8 to 20 minutes. Don't wait idle: while CI runs, write the next code and the RMCCore tests, and run them on Linux.

### 14.2 Swift on Linux (cloud session)
- Run `scripts/install-swift-linux.sh` early. It installs the current Swift 6 release for Ubuntu 24.04 (see https://www.swift.org/install/linux/ ; use the tarball or swiftly) into `/opt/swift` if `swift` is missing. Then `swift test --package-path Packages/RMCCore` gives you a fast loop.
- If `download.swift.org` is blocked (the environment's network allowlist), log it in BLOCKERS.md and rely on CI for the core tests too.
- The install may take a few minutes. Run it in the background if needed.

### 14.3 `scripts/ci.sh` must
1. Write `build/ci-output/report.md` with:
   - a header (commit, branch, Xcode version, UTC time);
   - one line per step: `- step: pass|FAIL`;
   - the first 60 error lines;
   - failing test names;
   - the screenshot list.

   Write the report even when steps fail (use a trap). Exit non-zero if any step failed.
2. Run `scripts/check-privacy.sh` (14.6).
3. Run `swift test --package-path Packages/RMCCore`.
4. `brew install xcodegen` if it's missing, then `xcodegen generate`.
5. Pick a simulator with `xcrun simctl list devices available -j | python3 scripts/pick-simulator.py`: the newest iOS runtime, preferring a standard 6.1–6.3 inch iPhone (no Plus, Max, SE or mini).
6. Run `xcodebuild test -project RememberMeChat.xcodeproj -scheme RememberMeChat -destination "id=$DEVICE" -derivedDataPath build/DerivedData -resultBundlePath build/Tests.xcresult CODE_SIGNING_ALLOWED=NO`, logged to `build/ci-output/xcodebuild.log`.
7. Run `scripts/screenshots.sh "$DEVICE" build/ci-output/screenshots`:
   - boot the device and install `build/DerivedData/Build/Products/Debug-iphonesimulator/RememberMeChat.app`;
   - override the status bar to 9:41;
   - for each screen, terminate, launch with `-RMCResetState YES -RMCMotion NO` plus the screen's arguments, wait 4 seconds, and run `xcrun simctl io <id> screenshot`.

   Screens, in order:
   1. `01-first-run`
   2. `02-map` (sample)
   3. `03-map-claude`
   4. `04-detail`
   5. `05-add`
   6. `06-grade` (sample, grade scenario not applied)
   7. `07-card` (grade scenario applied)
   8. `08-profile`
   9. `09-data`
   10. `10-forget`
   11. `11-privacy`
   12. `12-facts-chatgpt`
   13. `13-request-compose` (with `-RMCJurisdiction us-nj`)
   14. `14-requests`
   15. `15-rights`
   16. `16-report-card`
   17. `17-map-large-text`: sample and map, plus `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL`.

### 14.4 If the workflow file is missing or can't run
- **Missing:** if `.github/workflows/ios.yml` isn't on your branch, create it from Appendix A and push.
- **Push rejected:** if your GitHub connection can't push workflow files, remove it from that commit, keep the content in `docs/ios.yml.txt`, and log a blocker telling Andrew to add it. Then rely on Linux core tests and careful code.
- **Editing it:** only touch the workflow file if it's broken. Logic belongs in `scripts/`.
- **Runner label:** if `macos-26` sits queued for more than 15 minutes, try `macos-15` and log it. Don't use larger or paid runners.

### 14.5 Pull request
At the end, open one pull request from your branch into `main`:
```
REPO=$(git remote get-url origin | sed -E 's#(\.git)?$##' | awk -F/ '{print $(NF-1)"/"$NF}')
gh api "repos/$REPO/pulls" -X POST -f title="RememberMeChat for iPhone v1 (overnight build)" -f head="<your branch>" -f base=main -F body=@docs/OVERNIGHT-REPORT.md
```

### 14.6 `scripts/check-privacy.sh` (use as is)
```bash
#!/usr/bin/env bash
# Fails if app or core code contains networking, analytics, web views or third-party packages.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0
PATTERN='URLSession|URLRequest|NWConnection|NWPathMonitor|WKWebView|SFSafariViewController|CKContainer|Data\(contentsOf: *URL\(string|^[[:space:]]*import[[:space:]]+(Network|WebKit|SafariServices|CloudKit|Firebase[A-Za-z]*|Sentry|Mixpanel|Amplitude|Segment)\b'
if grep -RInE "$PATTERN" App Packages/RMCCore/Sources --include='*.swift'; then
  echo "Forbidden networking, web view or analytics code found."; fail=1
fi
if grep -nE '\.package\(' Packages/RMCCore/Package.swift; then
  echo "RMCCore must not declare package dependencies."; fail=1
fi
if grep -nE '^[[:space:]]*(url|github):' project.yml; then
  echo "project.yml must not reference remote packages."; fail=1
fi
[ "$fail" -eq 0 ] && echo "Privacy check passed."
exit $fail
```

### 14.7 `scripts/wait-ci.sh` and `scripts/ci-status.sh` (use as is)
```bash
#!/usr/bin/env bash
# Usage: scripts/wait-ci.sh [sha] [minutes]. Prints the CI report for the commit once it's on ci-results.
set -uo pipefail
SHA="${1:-$(git rev-parse HEAD)}"
MINUTES="${2:-9}"
end=$((SECONDS + MINUTES * 60))
while [ "$SECONDS" -lt "$end" ]; do
  if git fetch -q origin +refs/heads/ci-results:refs/remotes/origin/ci-results 2>/dev/null; then
    got="$(git show origin/ci-results:latest/sha.txt 2>/dev/null | tr -d '[:space:]')"
    if [ "$got" = "$SHA" ]; then
      git show origin/ci-results:latest/report.md
      exit 0
    fi
  fi
  sleep 30
done
echo "No CI result for $SHA yet. Run scripts/ci-status.sh $SHA to see whether the run started."
exit 2
```
```bash
#!/usr/bin/env bash
# Usage: scripts/ci-status.sh [sha]. Lists GitHub Actions runs for a commit through the REST API.
set -uo pipefail
SHA="${1:-$(git rev-parse HEAD)}"
REPO="$(git remote get-url origin | sed -E 's#(\.git)?$##' | awk -F/ '{print $(NF-1)"/"$NF}')"
gh api "repos/$REPO/actions/runs?head_sha=$SHA&per_page=5" \
  --jq '.workflow_runs[] | "\(.name)  \(.status)  \(.conclusion // "-")  \(.html_url)"'
```

### 14.8 `scripts/publish-results.sh` (runs on CI; use as is)
```bash
#!/usr/bin/env bash
# Force-pushes build/ci-output to the ci-results branch as latest/. Needs GH_TOKEN with contents: write.
set -euo pipefail
OUT="build/ci-output"
mkdir -p "$OUT"
[ -f "$OUT/report.md" ] || printf '# CI report\n\nNo report was written. Open run-url.txt for the log.\n' > "$OUT/report.md"
echo "${GITHUB_SHA}" > "$OUT/sha.txt"
echo "${GITHUB_REF_NAME}" > "$OUT/branch.txt"
echo "${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}" > "$OUT/run-url.txt"
TMP="$(mktemp -d)"
mkdir -p "$TMP/latest"
cp -R "$OUT"/. "$TMP/latest/"
cd "$TMP"
git init -q -b ci-results
git config user.name "rmc-ci"
git config user.email "rmc-ci@users.noreply.github.com"
git add -A
git commit -q -m "CI results for ${GITHUB_SHA}"
git push -q -f "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" HEAD:refs/heads/ci-results
echo "Published results for ${GITHUB_SHA}."
```

### 14.9 `scripts/testflight.sh` (M8; write it, don't expect to run it tonight)
It runs only from a manual workflow run with "testflight" ticked, and only when the secrets exist (Appendix A). Steps:
1. Write `ASC_KEY_P8` to `$RUNNER_TEMP/AuthKey_$ASC_KEY_ID.p8`.
2. `xcodegen generate`.
3. Archive:
   ```
   xcodebuild archive -project RememberMeChat.xcodeproj -scheme RememberMeChat \
     -destination 'generic/platform=iOS' -archivePath build/RMC.xcarchive \
     DEVELOPMENT_TEAM="$APPLE_TEAM_ID" CODE_SIGN_STYLE=Automatic \
     CURRENT_PROJECT_VERSION="$GITHUB_RUN_NUMBER" -allowProvisioningUpdates \
     -authenticationKeyPath … -authenticationKeyID "$ASC_KEY_ID" \
     -authenticationKeyIssuerID "$ASC_ISSUER_ID"
   ```
4. Write `build/ExportOptions.plist` with method `app-store-connect`, destination `upload`, signingStyle `automatic` and teamID.
5. Run `xcodebuild -exportArchive` with the same three authentication flags and `-allowProvisioningUpdates`. That uploads to TestFlight.

Fail with a clear message if any secret is missing.

---

## 15. Milestones (do them in order; each ends green on CI)

**M0: Bootstrap** (target ≤ 1 hour)
- Save the brief (rule 1).
- Write the skeleton:
  - `project.yml` with the app, unit-test and UI-test targets and the local package;
  - an `RMCCore` stub with one test;
  - an app that shows the wordmark;
  - all `scripts/`, `.gitignore`, README stub, LICENSE, and the docs stubs.
- Start the Linux Swift install. Push.
- **Done when** CI goes green end to end: privacy check, core test, project generation, build, an empty UI test, the `01-first-run` screenshot, and results published on `ci-results` and read back with `wait-ci.sh`.

**M1: Core logic** (RMCCore complete)
- Everything in 4.2 except geometry rendering, with all section 13 RMCCore tests and the data files from section 11.
- **Done when** all RMCCore tests pass on Linux (if available) and on CI.

**M2: Import and map**
- Design tokens and fonts; app shell with tabs; persistence; first run and sample mode; Add an AI (8.2); Map (8.3) with geometry and motion; Fact detail (8.4).
- **Done when:**
  - UI smoke steps 1 to 3 pass;
  - screenshots 01 to 05 match section 9 (check them visually: no overlapping pills, readable text, correct colors);
  - killing and relaunching keeps an imported vault (app test).

**M3: Grade and share**
- Grade (8.5), the results card (8.6), Copy my profile (8.7).
- **Done when** UI step 4 passes, screenshots 06 to 08 look right, and 12.3 and 12.4 pass in the app via the same RMCCore functions.

**M4: Your data**
- 8.8 and nudges (8.13).
- **Done when:**
  - backup → delete everything → restore gives back an identical vault (app test with the file store);
  - app lock and "Include in iPhone backups" work;
  - screenshot 09 looks right.

**M5: Forget**
- 8.9, the Forget list, and statuses on import.
- **Done when** the 12.2 forget rules hold end to end, and screenshot 10 looks right.

**M6: Privacy requests and rights**
- 8.10, 8.11, 8.14, 8.15, local reminders, appeal and complaint.
- **Done when:**
  - UI step 5 passes;
  - screenshots 11, 13, 14 and 15 look right;
  - the NJ letter in screenshot 13 matches 10.4.

**M7: Facts, transparency and ship-readiness**
- 8.12 with share card, 8.16, the app icon, the privacy manifest, accessibility pass, `docs/PRIVACY-POLICY.md`, `docs/APP-STORE.md` (section 16), and the README.
- **Done when:**
  - all screenshots exist and look right, including large text;
  - UI step 6 passes;
  - the privacy check passes.

**M8: Optional, only if time remains**
- `scripts/testflight.sh` (14.9).
- "Tidy up duplicates" with the merge prompt:
  - one line per visible fact, "f1: text";
  - parse `{"rmc_merge":"0.1","groups":[["f1","f2"]]}` leniently;
  - skip groups with conflicting grades;
  - merge into the member with the most sources (ties: shortest text);
  - Undo via `mergeUndo`.

---

## 16. Ship-readiness documents
- **`docs/APP-STORE.md`:**
  - name "RememberMeChat"; subtitle "See what your AIs know about you"; category Utilities;
  - a 170-character promotional text, a description and keywords (no other companies' trademarks in the name or subtitle);
  - App Privacy answer "Data Not Collected";
  - age rating questionnaire notes;
  - review notes: "No account needed. The app makes no network requests. It drafts emails the user sends from their own mail app. Try 'Try a sample person' on the first screen."
  - support URL (the repo's issues page) and privacy policy URL (`docs/PRIVACY-POLICY.md` on GitHub);
  - which CI screenshots to use. App Store Connect needs 6.9-inch screenshots; note that a Pro Max simulator run is needed.
- **`docs/PRIVACY-POLICY.md`** says, in plain English:
  - RememberMe collects nothing;
  - it has no servers and no network code;
  - data stays on the device and in device backups if the person allows it;
  - how to delete it (Your data › Delete everything, or delete the app);
  - contact via the GitHub repo.
- **`README.md`:**
  - what it is;
  - the honesty rules;
  - how to verify the privacy claims (`scripts/check-privacy.sh`, App Privacy Report);
  - how to build on a Mac (`brew install xcodegen && xcodegen generate`, open the project);
  - how CI works;
  - the data sources and their `lastVerified` date.

---

## 17. Definition of done and the final report
**Done** means:
- M0 to M7 are met;
- the latest commit on your branch has a green CI report on `ci-results` with fresh screenshots, and you've printed that report in this conversation;
- `docs/OVERNIGHT-REPORT.md` is complete and pushed;
- the pull request is open.

If CI could never run, done means instead:
- `docs/BLOCKERS.md` explains why;
- all RMCCore tests pass on Linux;
- the app code is complete and reviewed against section 8.

**`docs/OVERNIGHT-REPORT.md`** must contain:
1. Start and end time, and hours worked.
2. Status per milestone (done, partial or not started), one line each.
3. **What to look at first:** links to `ci-results/latest/screenshots/` and the latest run URL.
4. **Andrew's morning checklist,** in order:
   1. Review the pull request and merge it.
   2. Run the master prompt in ChatGPT, Claude, Gemini, Grok and Copilot on personal accounts, and paste each reply into the app. Real replies go only in the gitignored `fixtures/real/`; never commit them.
   3. Change `BUNDLE_ID` and fill in `[COPYRIGHT HOLDER]` and `[YOUR REPO URL]`.
   4. For TestFlight:
      1. Join the Apple Developer Program.
      2. Create the app record in App Store Connect with the same bundle ID.
      3. Create a Team API key with Admin access (Users and Access › Integrations › App Store Connect API).
      4. Add the repo secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (the .p8 file's text) and `APPLE_TEAM_ID`.
      5. Run the workflow manually with "testflight" ticked.
      6. Install the TestFlight app on the iPhone.
   5. Re-check the dated facts in `services.json` before launch.
   6. Have a lawyer glance at the request templates (10.4 and 10.5).
5. Decisions made (link to DECISIONS.md) and blockers (link to BLOCKERS.md).
6. Known issues and suggested next steps, at most 10 lines.

---

## Appendix A: `.github/workflows/ios.yml` (Andrew adds this before the session)
```yaml
name: iOS

on:
  push:
    branches-ignore:
      - ci-results
  workflow_dispatch:
    inputs:
      testflight:
        description: "Upload a TestFlight build (needs the App Store Connect secrets)"
        type: boolean
        default: false

permissions:
  contents: write

concurrency:
  group: ios-${{ github.ref }}
  cancel-in-progress: true

jobs:
  build-and-test:
    runs-on: macos-26
    timeout-minutes: 60
    steps:
      - name: Check out
        uses: actions/checkout@v4

      - name: Build, test and take screenshots
        run: |
          if [ -f scripts/ci.sh ]; then
            bash scripts/ci.sh
          else
            echo "scripts/ci.sh isn't in the repo yet, so there's nothing to build."
          fi

      - name: Upload a TestFlight build
        if: ${{ github.event_name == 'workflow_dispatch' && inputs.testflight }}
        env:
          ASC_KEY_ID: ${{ secrets.ASC_KEY_ID }}
          ASC_ISSUER_ID: ${{ secrets.ASC_ISSUER_ID }}
          ASC_KEY_P8: ${{ secrets.ASC_KEY_P8 }}
          APPLE_TEAM_ID: ${{ secrets.APPLE_TEAM_ID }}
        run: bash scripts/testflight.sh

      - name: Publish results to the ci-results branch
        if: ${{ always() }}
        env:
          GH_TOKEN: ${{ github.token }}
        run: |
          if [ -f scripts/publish-results.sh ]; then
            bash scripts/publish-results.sh
          fi

      - name: Keep logs and screenshots as an artifact
        if: ${{ always() }}
        uses: actions/upload-artifact@v4
        with:
          name: ci-output-${{ github.sha }}
          path: build/ci-output
          if-no-files-found: ignore
          retention-days: 14
```

## Appendix B: the `/goal` line (Andrew sends this to start, or after the brief)
```
/goal Build RememberMeChat for iPhone exactly as specified in OVERNIGHT-PROMPT.md (repo root or docs/, or the first message of this session). Read all of it first and follow section 0. The goal is met when section 17's definition of done holds: milestones M0–M7 meet their checks, the latest commit on the working branch has a green CI report on the ci-results branch with fresh screenshots and you've printed that report here, docs/OVERNIGHT-REPORT.md is complete and pushed, and the pull request into main is open. If CI can't run at all, the alternative in section 17 counts as met. Record blockers in docs/BLOCKERS.md and keep going rather than stopping. Stop after 10 hours of work, once the report and pull request are done.
```
