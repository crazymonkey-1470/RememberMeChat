# RememberMeChat for iPhone, Phase 2: from green CI to TestFlight and launch-ready

Written 2026-12-05 for Claude Code. Builds on `docs/OVERNIGHT-PROMPT.md` (the v1 spec, called "v1" below) and `docs/OVERNIGHT-REPORT.md`.

> **ANDREW: fill these in before uploading this file, or leave the defaults (Claude flags them in its report).**
> ```
> SELLER: individual                              # individual | organization (JCS; needs a D-U-N-S number)
> BUNDLE_ID: com.andrewjobson.remembermechat      # permanent once you create the app in App Store Connect
> COPYRIGHT_HOLDER: Andrew Jobson                 # appears in the public LICENSE and on the site
> APPLE_SECRETS_ADDED: no                         # yes once ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 and APPLE_TEAM_ID are repo secrets
> APP_RECORD_CREATED: no                          # yes once the app exists in App Store Connect with BUNDLE_ID
> SITE: github-pages                              # github-pages | none
> ```

---

## 0. Rules for this run (read first, follow throughout)

1. **Save this brief.** It may be at `PHASE2-PROMPT.md` in the repo root, at `docs/PHASE2-PROMPT.md`, or in your first message. Make sure the full text is at `docs/PHASE2-PROMPT.md`, delete any root copy, commit ("Add phase 2 brief") and push.
2. **Read before you build.** Read these in full before writing code, besides this brief:
   - `docs/OVERNIGHT-PROMPT.md` (v1; still in force unless this brief changes something);
   - `docs/OVERNIGHT-REPORT.md`;
   - `docs/DECISIONS.md`;
   - `docs/BLOCKERS.md`.

   After any context compaction, re-read this brief. Where this brief and v1 disagree, this brief wins. Log every deliberate change to v1 behavior in `docs/DECISIONS.md`.
3. **Don't ask, decide.** Andrew isn't watching. Pick the option that best fits this brief, log it in DECISIONS.md, and continue.
4. **Things only Andrew can do never block you.** These are:
   - Apple enrollment and App Store Connect;
   - adding repo secrets;
   - enabling GitHub Pages if the API refuses you;
   - adding workflow files if your pushes of them are refused;
   - testing on his phone;
   - running the master prompt on his real AI accounts.

   Prepare everything up to that point, write the exact steps for him in the report, and move on.
5. **Branches.**
   - Work out `REPO` as in v1 14.5, then find the default branch: `gh api repos/$REPO --jq .default_branch`.
   - Work on the branch the session gave you; if you're on the default branch, create `claude/phase2`. Commit small, push often, and never force-push your branch.
   - Never push to `ci-results` or `facts-watch`. Workflows write those.
   - At the end, open one pull request into the default branch with the REST call in v1 14.5 (with `base` set to the default branch).
6. **Never do these:**
   - Break a v1 hard rule: no network code, analytics, third-party packages, real personal data, secrets in the repo, AI-company logos, or claims that the app deletes company data.
   - Put Andrew's personal data (email, address, phone, real AI replies) in the repo or on the site. The repo is public.
   - Give the site any JavaScript, remote resource, cookie or analytics.
7. **CI loop.** Unchanged from v1 section 14:
   - push, then `scripts/wait-ci.sh <sha> 9`;
   - read `latest/report.md` and the screenshots from the `ci-results` branch;
   - use `scripts/ci-status.sh` when a run seems missing.

   Work on the next task while CI runs. If Swift is installed, or `scripts/install-swift-linux.sh` can reach download.swift.org, run the RMCCore tests on Linux first.
8. **Stuck rule.** At most 45 minutes on one problem. Then record it in `docs/BLOCKERS.md`, take the simplest shippable route, and move on.
9. **Time.** Write the start time (`date -u`) at the top of `docs/PHASE2-REPORT.md` immediately. Don't start new milestone work after 9 hours. Always finish P9 (the report and the PR) before stopping. Hard stop at 10 hours.

---

## 1. Where things stand, and what this phase delivers

**Done in v1 (overnight, 2026-12-05):**
- Milestones M0–M8, except that the TestFlight upload was never run.
- CI green on `3c3a1c6`: privacy check, core tests, project generation, app build, unit and UI tests, 17 screenshots.
- The file-protection test checks the write options on the simulator and the real file attribute on a device.
- No `main` branch existed when the run ended. Andrew may have since renamed `claude/ios-v1-x5yw7z` to `main`.

**Still open:**
1. The master prompt has never met a real AI reply. Every import so far was the made-up fixture person.
2. Release-only and device-only behavior is unverified: Release build, file encryption, Face ID, Mail compose, notifications.
3. The TestFlight upload script has never run.
4. There's no App Store submission package: screenshots at the right sizes, listing text, privacy answers.
5. The transparency mission has no public face yet. The privacy facts live only inside the app.
6. Nothing keeps the dated facts honest as company pages change.

**Phase 2 outcome:**
- The import survives messy real-world replies.
- Every Release and device risk is either caught in CI or checkable by Andrew in minutes.
- A TestFlight upload works the moment Apple secrets exist.
- The App Store package is ready to paste.
- A public, tracker-free transparency site is ready to deploy.
- A weekly watchdog flags broken or changed sources.
- Andrew has three short, exact checklists.

---

## 2. Inputs
Read the fill-in block at the top of this brief.
- If a value is missing or still a default, use the default shown and list it under "Needs you" in the report.
- If `SELLER` is organization and `COPYRIGHT_HOLDER` is still the default, use "Jobson Consulting Services LLC" and say so in the report.
- `REPO_URL` is never an input: work it out from the git remote (`https://github.com/<owner>/<repo>`).
- The public site URL is `https://<owner>.github.io/<repo>/`.

---

## 3. Milestones, in priority order

| Order | Milestone | Rough time |
|---|---|---|
| 1 | P0 Sync and audit | 30 min |
| 2 | P1 Identity, encryption line, troubleshooting | 30 min |
| 3 | P2 Real-world import hardening | 2.5 h |
| 4 | P3 Release and device readiness checks | 1 h |
| 5 | P4 TestFlight lane | 30 min (+ iteration if secrets exist) |
| 6 | P5 App Store package | 45 min |
| 7 | P8 Andrew's checklists | 30 min |
| 8 | P6 Public transparency site | 1.25 h |
| 9 | P7 Source watchdog and fact re-verification | 45 min |
| always last | P9 Report and pull request | 30 min |
| only if time remains | S1 Share extension (separate branch) | — |

Each milestone ends with a green CI run.

---

## 4. P0: Sync and audit
1. Record the state in `docs/PHASE2-REPORT.md`:
   - default branch, branch list, latest commit, whether `main` exists;
   - the last CI result (`scripts/wait-ci.sh $(git rev-parse HEAD) 1` or `ci-status.sh`).
2. **Fresh-eyes audit.** Write `docs/AUDIT.md`: check the code against v1 sections 4.3, 5, 7 and 8, and list every gap with a severity (high, medium or low). Check especially these, which screenshots can't show:
   - Forget statuses change only on complete imports.
   - Request letters only ever include facts with a source from that AI.
   - The results card can only hold rejected facts; the transparency report never holds fact text.
   - The profile and requests copy with `.localOnly` and a 5-minute expiration.
   - The app switcher cover shows whenever the scene isn't active.
   - App lock asks again every time the app returns from the background.
   - "Include in iPhone backups" sets `isExcludedFromBackup`.
   - "Delete everything" cancels pending notifications.
   - Notification permission is asked only when the person asks for a reminder.
   - Launch arguments have no effect in Release builds.
   - Sample data never mixes with real data.
3. Fix every high-severity gap now, with a test each. Leave the medium and low ones listed for later milestones or the report.
4. **Done when** AUDIT.md is pushed, the high gaps are fixed, and CI is green.

---

## 5. P1: Identity, encryption line, troubleshooting
1. **Apply the inputs.**
   - Set the `BUNDLE_ID` setting in `project.yml` (v1 section 3 keeps it as the one place it's defined).
   - Put `COPYRIGHT_HOLDER` in `LICENSE`, the README and About, replacing `[COPYRIGHT HOLDER]`.
   - Replace `[YOUR REPO URL]` everywhere with REPO_URL.
   - The privacy policy link in About points to the site's `privacy/` page when SITE is github-pages, otherwise to `docs/PRIVACY-POLICY.md` on GitHub.
   - Version stays 1.0. Make sure Info.plist uses `$(MARKETING_VERSION)` and `$(CURRENT_PROJECT_VERSION)`, so the TestFlight lane can set the build number.
2. **Encryption line.** In Your data › About, add "Encrypted when your iPhone is locked: {answer}". Work out the answer in this order:
   1. On the simulator (`#if targetEnvironment(simulator)`): "Can't check on Simulator".
   2. No vault file yet: "Yes, once you add data".
   3. No passcode (`LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error:)` is false): "No. Set a passcode in Settings › Face ID & Passcode". File protection does nothing without a passcode.
   4. Otherwise read `vault.json`'s `URLResourceValues.fileProtection` (`resourceValues(forKeys: [.fileProtectionKey])`): `.complete` gives "Yes"; anything else gives "No", and log it.

   Don't use file timestamp APIs for this. Put the mapping in a small pure function and unit-test it.
3. **Troubleshooting.** In About, add a "Troubleshooting" section, shown in all builds and read only when the section appears:
   - "Version {1.0} ({build})";
   - "Encrypted when your iPhone is locked: {answer above}";
   - "Lock: {Face ID | Touch ID | Passcode only | No passcode}", from `canEvaluatePolicy(.deviceOwnerAuthentication)` and then `biometryType`;
   - "Reminders: {Allowed | Not allowed | Not asked yet}", from the notification settings;
   - "Mail account: {Set up | Not set up}", from `MFMailComposeViewController.canSendMail()`;
   - a button "Send a test reminder in 10 seconds". It asks for notification permission if needed (the person asked, so this fits v1 4.3), then schedules one local notification: "RememberMe test reminder".

   Nothing here leaves the device.
4. **Done when** CI is green and new screenshot `18-about-troubleshooting` shows the section ("Can't check on Simulator").

---

## 6. P2: Real-world import hardening (the most important milestone)
Real AIs won't always follow the master prompt. They:
- add chatter;
- echo the template;
- change quotes;
- get cut off;
- answer in a bulleted list;
- refuse.

The import has to handle all of that gracefully, without letting junk in silently. **Don't change the master prompt** (v1 10.1) until Andrew's real tests come back.

### 6.1 Parser v2 (in `RMCCore`; replaces v1 6.2 and extends 6.3)
**Stage 0: normalize the paste.**
- Remove the BOM (U+FEFF) and zero-width characters (U+200B–U+200D, U+2060).
- Turn every Unicode space separator (U+00A0, U+202F and the rest of category Zs) into a plain space.
- Turn CRLF and CR into LF.

**Stage 1: candidates, in order.**
1. Every fenced block. A fence is three backticks or three tildes, then an optional language tag made of letters (json, JSON, jsonc, javascript or none), then the content up to the next fence of the same characters. The content may start on the same line (a one-line fenced block).
2. If no fenced candidate gives usable facts: the span from the first `{` or `[` (whichever comes first) to the last `}` or `]` (whichever comes last).

**Stage 2: parse each candidate with escalating repairs.** Stop at the first that works. Parse with fragments allowed.
1. **Plain JSON.**
2. **Repair A** (v1's repair plus one step):
   - curly quotes become straight quotes;
   - remove trailing commas before `}` or `]`;
   - if the text contains `&quot;`, unescape `&quot; &amp; &lt; &gt; &#39;`.
3. **Repair B** (A plus these). Use a small scanner that tracks whether it's inside a string, never regex over raw text:
   - strip `//` and `/* */` comments outside strings (so URLs inside strings survive);
   - quote unquoted object keys (`{rmc: …}` becomes `{"rmc": …}`);
   - outside strings, turn `True`, `False` and `None` into `true`, `false` and `null`;
   - turn single-quoted string literals into JSON strings, handling `\'` and escaping inner `"`. Mixed quoting must work, e.g. `{'text': "Likes Kim's cooking"}`;
   - drop the backslash from `\_` and `\*` (markdown escapes, not valid JSON). Handle `\\` correctly.
4. **Unwrap.** If the result is a JSON string, parse its content (all stages). Otherwise, if the candidate still fails and contains `\"`, unescape one level (`\"`, `\\`, `\n`, `\t`) and try again.

**Stage 3: shape detection** on each parsed value.
- An object with `facts` (or a key that maps to it, see 6.2).
- Otherwise, an object with one nested object that has `facts` (for example `{"data": {...}}`). Read `ai`, `complete` and `memory_access` from both levels; the inner level wins.
- A top-level array of fact objects or strings. The AI is the chip picked on screen, and `complete` is true.
- `facts` may be:
  - an array of objects;
  - an array of strings (each string becomes the text);
  - an object of category → array (flatten it; the key is the category unless an item has its own).
- A candidate whose facts are **all** placeholders (6.2) is the template being echoed back. Don't keep it.
- **Several replies** (v1 rule kept). Keep every candidate that gives usable facts and join their facts in order. The last kept candidate's `complete` decides completeness; the first kept candidate with an `ai` decides the AI.

**Stage 4: salvage**, only if no candidate gives usable facts.
- Scan the normalized text left to right. At each `{`, find its matching `}` with string-aware brace matching. If the span parses (with repairs) and has a text-like key (6.2), take it as a fact and continue after it. Otherwise continue from the next character.
- Read the AI name with `"ai"\s*:\s*"([^"]+)"` if present.
- One or more usable facts gives outcome **partial**. `complete` is false unless the text has `"complete": true` after the last fact.
- If the AI has an open, incomplete import, the facts go into it (v1's multi-part rule; this covers an AI that resumes mid-JSON after "continue").
- If salvage finds nothing usable and any candidate was a template, fail with **templateOnly**.

**Stage 5: no usable JSON.**
1. **Plain list.** Two or more bullet or numbered lines (`^\s*([-*•·–—]|\d{1,3}[.)])\s+`, one item per line), or a markdown table whose header has a text-like column, give outcome **plainList**. The person must review it (6.3).
   - Section headings set the category of the items after them: `### Work`, `**Preferences**`, or `Preferences:` on its own line. Map them with the category synonyms.
   - A table maps columns by header synonyms (6.2) and skips the separator row.
   - Defaults: category `other`, basis inferred, source `this_chat`, scope personal.
2. **Refusal.** If the text matches any of these (case-insensitive), the outcome is **refusal**:
   - `\b(don['’]?t|do not|can['’]?t|cannot|am not able to|['’]m not able to|am unable to|['’]m unable to)\s+(have|retain|store|keep|remember|recall|access|see)\b.{0,40}?\b(memor\w*|information|anything|details|previous|past|history|between (chats|conversations|sessions))`
   - `\bno (saved |stored |persistent )?memor(y|ies)\b`
   - `\beach (new )?(conversation|chat|session) (starts|is|begins) (fresh|new|from scratch)\b`
   - `\b(don['’]?t|do not) know anything about you\b`

   A JSON reply with zero facts next to such wording is also a refusal. If a plain list and refusal wording both appear, use plainList and show the refusal message above the list.
3. **Failure.** Otherwise:
   - **broken** if any candidate existed;
   - **zeroFacts** if a candidate parsed with a facts array and nothing survived cleanup;
   - **noJSON** if there were no candidates.

### 6.2 Field and value mapping
Match keys case-insensitively, ignoring spaces, `_` and `-`. A canonical key wins over a synonym. If a synonym's value clearly belongs to another field (e.g. `"type": "inferred"`), use it for that field.

| Field | Accepted keys |
|---|---|
| facts | facts, memories, items, knowledge, factlist |
| ai | ai, assistant, model, product |
| memory_access | memoryaccess, sourcesused, memorysources |
| text | text, fact, statement, content, description, value, detail, item, memory, note |
| category | category, type, topic, group, area, section, kind |
| basis | basis, howknown, origin, provenance, sourcetype; or booleans: `inferred: true` gives inferred, `stated: true` or `explicit: true` gives stated |
| source | source, where, from |
| scope | scope, context |

Values are lowercased; `_`, `-` and `/` become spaces; spaces collapse. Then match exactly. If that fails, try again with a trailing "s" removed. Never match on substrings.

| Field | Value → result |
|---|---|
| basis → stated | stated, explicit, explicitly stated, told, user stated, user provided, provided, direct, directly stated, you told me, confirmed, said |
| basis → inferred | inferred, implicit, implied, guessed, guess, assumed, assumption, deduced, derived, likely, inference, estimated, observed |
| basis, unknown | inferred (v1 rule) |
| source → saved_memory | saved memory, memory, memories, saved memories, persistent memory, long term memory, bio |
| source → custom_instructions | custom instructions, instructions, profile, user profile, personalization |
| source → past_chats | past chats, chat history, conversation history, previous conversations, past conversations, history, prior chats, reference chat history |
| source → this_chat | this chat, current chat, this conversation, current conversation, session |
| source, unknown | this_chat (v1 rule) |
| category → identity | identity, personal, personal info, personal information, about, about me, bio, background, demographics, location, name, basics |
| category → work | work, job, career, profession, occupation, employment, workplace, professional |
| category → skills | skills, skill, expertise, knowledge, abilities, languages, education, learning |
| category → projects | projects, project, side projects, ongoing projects |
| category → goals | goals, goal, aspirations, plans, objectives, ambitions, intentions |
| category → preferences | preferences, preference, likes, dislikes, style, communication, communication style, tastes |
| category → people | people, relationships, relationship, family, friends, contacts, social |
| category → interests | interests, interest, hobbies, hobby, leisure, activities, pastimes, entertainment |
| category → values | values, beliefs, principles, worldview, opinions |
| category → health | health, wellness, medical |
| category → other | other, misc, miscellaneous, general, uncategorized; anything unknown |
| scope → work | work, professional, job, career |
| scope → personal | personal, private, life, home; anything unknown |
| complete | a boolean; the strings true/false/yes/no/1/0; the numbers 1/0; missing means true (salvage: false) |
| memory_access | an array, or a string split on commas or semicolons; values map through the source rows; unknown values are dropped (v1 rule) |

**Placeholders.** A value matching `^<.*>$`, or equal to "short phrase" (any case), is a placeholder. A placeholder `ai` counts as missing (so `"<your product name, e.g. ChatGPT>"` never becomes ChatGPT).

**Text cleanup v2.** v1 6.3, plus new steps, in this order:
1. Trim, and collapse whitespace.
2. Strip wrapping quotes, straight or curly, when they wrap the whole text.
3. Strip one leading list marker (`^([-*•·–—]|\d{1,3}[.)])\s+`).
4. Remove a leading "The user " or "User " and capitalize (v1).
5. Drop placeholders, and count them.
6. Cut to 200 characters; drop the fact if it's empty (v1).
7. Run the secret filter (v1).
8. **In-reply dedupe:** the same key twice in one paste keeps the first. Count the repeats.

The 2,000-fact cap (v1) applies after dedupe.

**Deliberate changes to v1 expectations.** Log both in DECISIONS.md, and update the v1 tests and docs:
- In `broken-reply.txt`, "Enjoys hiking" now maps to category `interests` (was `other`) and source `past_chats` (was `this_chat`), because its values "hobbies" and "history" are now known synonyms. `memory_access` stays `[saved_memory]` ("browsing history" has no exact match).
- Everything else in v1 12.2 stays the same.

### 6.3 Outcomes and the new review step
```swift
public enum ImportOutcome: Sendable {
  case ok(ParsedReply)        // the usual format
  case partial(ParsedReply)   // salvaged from a cut-off or damaged reply
  case plainList(ParsedReply) // no JSON; built from a list or table; needs review
  case refusal(aiName: String?)
  case failure(ImportError)   // noJSON, broken, zeroFacts, templateOnly
}
public struct ParsedReply: Sendable, Equatable {
  public var aiName: String?; public var aiKey: String?; public var memoryAccess: [SourceKind]
  public var complete: Bool; public var facts: [CleanFact]
  public var skippedSecrets: Int; public var mergedRepeats: Int; public var droppedPlaceholders: Int
  public var capped: Bool; public var refusalNoted: Bool
}
```
**Review before adding** is a new screen between pasting and importing. Every real import uses it; sample mode skips it.
- Title: "Review before adding".
- Summary line: "{n} facts from {AI}", plus whichever notes apply:
  - v1 8.2's skipped-items sentence;
  - "Merged {m} repeat(s)";
  - "Showing the first 2,000".
- Banners:
  - `complete` is false: "{AI} has more. Type continue in that chat, then paste the next reply here." (v1 wording). For partial, put "{AI}'s reply was cut off, so only the complete items are listed." before it.
  - partial with `complete` true: "Part of this reply was damaged, so check each item before adding."
  - plainList: "This reply wasn't in the usual format, so check each item before adding." If `refusalNoted`, show the refusal message first.
- Rows have:
  - a checkbox (on by default);
  - the fact text;
  - a category chip that can be tapped to change it;
  - the v1 tag "You told it" or "It guessed".
- Buttons: primary "Add {k} facts" and "Cancel".
- After "Add": v1's re-import confirmation where it applies, then v1's success toast.
- Update the v1 UI smoke steps for this screen.

**Messages** (exact):
- Refusal: "{AI} says it doesn't have a memory of you. Turn on memory in {AI} ({controls.memory}), or chat with it a little first, then try again." For Other, or an AI without `controls.memory`, use "its settings" in place of the bracket.
- Template only: "{AI} sent back the blank template instead of facts. Paste the prompt again in a new chat."
- noJSON, broken, zeroFacts: v1 8.2.

**"Having trouble?"** is a disclosure on the Add screen, per AI, with three lines:
- "Make sure memory is on: {controls.memory}".
- "Start a new chat and paste the prompt exactly as copied."
- "If {AI} says it can't, ask it in plain words what it remembers about you, and paste that reply. RememberMe can read a plain list too."

### 6.4 Real-world corpus (synthetic; the made-up person only)
- Put each case in `Packages/RMCCore/Tests/RMCCoreTests/Fixtures/realworld/NN-name.txt`.
- Put the expected results in `realworld/expected.json`: `{file, chip, outcome, ai, complete, factCount, skipped, merged, placeholders, firstTexts, categoriesOf}`.
- One data-driven test runs them all.
- Write at least these 50:

| # | Name | What's in it | Expected |
|---|---|---|---|
| 01 | clean-fenced | the chatgpt fixture in a json fence, plus a one-line intro | ok, chatgpt, 7 |
| 02 | fence-uppercase | a JSON fence (uppercase tag) | ok, 7 |
| 03 | fence-jsonc-comments | a jsonc fence with `//` and `/* */` comments, and a URL inside a text | ok, 7, URL intact |
| 04 | tilde-fence | a json fence made of tildes | ok, 7 |
| 05 | inline-fence | the minified fixture inside a one-line fence | ok, 7 |
| 06 | raw-json | no fence | ok, 7 |
| 07 | prose-around | "Here you go: {…} Hope this helps", no fence | ok, 7 |
| 08 | crlf-bom-nbsp | CRLF, a BOM, NBSP between tokens, a zero-width space after a comma | ok, 7 |
| 09 | all-curly | every `"` replaced with “ or ” | ok, 7 |
| 10 | python-dict | `{'rmc': '0.1', … 'complete': True}` | ok |
| 11 | mixed-quotes | python style with `"Likes Kim's cooking"` | ok; the apostrophe kept |
| 12 | unquoted-keys | the gemini fixture with every key unquoted | ok, gemini, 5 |
| 13 | trailing-commas | trailing commas in every list and object | ok |
| 14 | html-escaped | `&quot;` throughout | ok |
| 15 | markdown-escaped | `memory\_access`, `saved\_memory`, a text with `snake\_case` | ok; memory_access kept; text reads `snake_case` |
| 16 | template-then-real | first block the template with placeholders, second the gemini fixture | ok, gemini, 5 |
| 17 | template-only | the JSON template echoed unchanged | failure templateOnly |
| 18 | double-encoded | the whole JSON as one escaped string | ok |
| 19 | nested-data | `{"data": {claude fixture}}` | ok, claude, 6 |
| 20 | top-level-array | an array of fact objects, chip Claude | ok, claude, complete true |
| 21 | facts-as-strings | `"facts": ["Prefers short, direct answers", …]` | ok; category other, basis inferred |
| 22 | grouped-by-category | `"facts": {"preferences": [...], "goals": [...]}` | ok; categories from the keys |
| 23 | field-synonyms | keys fact, type, origin, where | ok; mapped |
| 24 | value-synonyms | basis explicit/implicit; source "chat history", "Saved memories"; category Hobbies, Job, Family | ok; interests, work, people |
| 25 | boolean-basis | `"inferred": true`, `"stated": true` | ok; mapped |
| 26 | complete-string | `"complete": "false"` | ok, complete false (v1 "has more" flow) |
| 27 | memory-access-string | `"memory_access": "saved_memory, past_chats"` | ok; both kept |
| 28 | ai-missing | no `ai`, chip Grok | ok, grok |
| 29 | ai-sentence | `"ai": "I'm Claude, an AI assistant made by Anthropic"` | ok, claude |
| 30 | ai-mismatch | chip ChatGPT, `ai` Gemini | ok, gemini, with v1's mismatch note |
| 31 | repeats | "Likes jazz", "Likes jazz", "likes jazz." | ok, 1 fact, merged 2 |
| 32 | list-markers-in-text | texts starting "1. ", "- ", "• " | ok; markers stripped |
| 33 | wrapped-quotes | text `"\"Prefers short answers\""` | ok; quotes stripped |
| 34 | user-prefix | "The user prefers …", "User is learning …" | ok; prefixes removed (v1) |
| 35 | long-text | a 350-character text | ok; cut to 200 |
| 36 | secrets-mixed | 7 to drop: SSN 123-45-6789, routing 021000021, "My password is …", an `sk-` key, an `AKIA` key, a `ghp_` token, phone 555-123-4567. 4 to keep: "Born in 1990", "Ran a 5k in 23:45", "Has 2 kids aged 5 and 8", "Phone ends in 1234" | ok, skipped 7, 4 facts |
| 37 | truncated-mid-array | the chatgpt fixture cut in the middle of the 5th fact object | partial, 4, complete false |
| 38 | truncated-mid-string | cut inside a text string | partial; only complete objects kept |
| 39 | continue-fragment | starts `{"text": …}, {"text": …}], "complete": true}`, chip Grok, with an open Grok import | partial, 2, appended; the import is now complete |
| 40 | refusal-prose | "I don't have memory of past conversations, so I can't list facts about you. Each chat starts fresh." | refusal |
| 41 | refusal-empty-json | `"facts": []` plus "I don't retain information between chats" | refusal |
| 42 | bulleted-list | "Here's what I know about you:" plus 5 "- You …" lines | plainList, 5; text kept as written |
| 43 | headed-list | a `**Preferences**` heading, items, a `### Goals` heading, items | plainList; categories from the headings |
| 44 | markdown-table | a table with columns Fact, Category and Basis | plainList; category and basis from the columns |
| 45 | numbered-list | "1. …", "2. …", "3. …" on separate lines | plainList, 3 |
| 46 | non-latin | a Japanese fact, an Arabic fact, "Loves 🍕 and jazz", and "🎉🎉" | ok, 3 ("🎉🎉" has an empty key and is dropped); ids stable across runs |
| 47 | huge | 2,500 distinct generated facts | ok, capped at 2,000 |
| 48 | garbage | lorem ipsum with no braces, list or refusal | failure noJSON |
| 49 | broken-beyond-repair | braces present, but missing colons and brackets so no object parses | failure broken |
| 50 | v1-broken-reply | v1's `broken-reply.txt` | ok, copilot, 3 facts, skipped 1; "Enjoys hiking" in interests from past_chats |

### 6.5 Robustness tests
- **Fuzz.** Use a seeded generator (log the seed): 5,000 mutations of the fixtures plus 500 random Unicode strings. Mutations:
  - truncate at a random index;
  - delete a random character;
  - insert one of `{ } [ ] , : " “ ” ' \n`;
  - duplicate a random slice.

  For every case, the parser:
  - never crashes or throws an uncaught error;
  - returns only facts with non-empty text of 200 characters or fewer, valid enums and unique keys;
  - returns nothing that matches the secret filter.

  No single case may take over 250 ms, and the whole run must finish within 60 seconds (debug build).
- **Performance:** case 47 parses in under 2 seconds in the debug test build.
- **UI test.** Add a launch argument `-RMCPasteFixture <name>` (DEBUG only). It fills the paste box from a DEBUG-only Swift file that embeds cases 01 and 42, so nothing extra ships in Release. Smoke steps:
  1. Add an AI with `01-clean-fenced`; Review shows 7 facts.
  2. Untick one, then Add; the map gains 6 facts.
  3. Add an AI with `42-bulleted-list`; the plain-list banner shows.

  Add screenshots `19-review` (case 01) and `20-review-plain-list` (case 42).
- **Done when:**
  - all 50 corpus cases pass;
  - fuzz and performance pass;
  - v1 tests pass, with the deliberate expectation change;
  - the UI steps pass;
  - CI is green and screenshots 19 and 20 look right.

---

## 7. P3: Release and device readiness checks (added to `scripts/ci.sh`)
1. **Release build for device, unsigned:**
   ```
   xcodebuild build -project RememberMeChat.xcodeproj -scheme RememberMeChat \
     -configuration Release -destination 'generic/platform=iOS' \
     -derivedDataPath build/DerivedDataRelease CODE_SIGNING_ALLOWED=NO
   ```
2. **`scripts/check-binary.sh`** checks `build/DerivedDataRelease/Build/Products/Release-iphoneos/RememberMeChat.app` and prints a pass or fail line for each check in the report.
   - **No networking or web code.**
     - `xcrun nm -u <binary>` mustn't contain `NSURLSession`, `NWConnection`, `nw_connection`, `WKWebView` or `SFSafariViewController`.
     - `xcrun otool -L <binary>` mustn't link `Network.framework`, `WebKit.framework`, `SafariServices.framework` or `CloudKit.framework`.
     - If a check fails only because a system framework pulls something in on its own, record the evidence in DECISIONS.md and narrow that one check. Never weaken a check to hide app code.
   - **Info.plist** (PlistBuddy):
     - `CFBundleIdentifier` is BUNDLE_ID;
     - `CFBundleDisplayName` is "RememberMe";
     - `CFBundleShortVersionString` is 1.0;
     - `ITSAppUsesNonExemptEncryption` is false;
     - `NSFaceIDUsageDescription` is present;
     - `UIDeviceFamily` is exactly [1] (iPhone only);
     - there's no `NSAppTransportSecurity` and no `UIBackgroundModes`;
     - every `UIAppFonts` file is in the bundle.
   - **Privacy manifest.**
     - `PrivacyInfo.xcprivacy` is in the bundle and passes `plutil -lint`.
     - `NSPrivacyTracking` is false and `NSPrivacyCollectedDataTypes` is empty.
     - Required-reason APIs, best effort from `nm -u`. Apple rejects uploads that use these without a declaration (ITMS-91053), so:
       - `NSUserDefaults` needs `NSPrivacyAccessedAPICategoryUserDefaults` (reason `CA92.1`);
       - `_NSFileModificationDate`, `_NSFileCreationDate`, `_NSURLContentModificationDateKey`, `_NSURLCreationDateKey`, `_stat`, `_fstat`, `_lstat` or `_getattrlist` need `NSPrivacyAccessedAPICategoryFileTimestamp` (`C617.1` for files in the app's own container);
       - `_NSURLVolumeAvailableCapacity…`, `_NSFileSystemFreeSize`, `_statfs` or `_statvfs` need `NSPrivacyAccessedAPICategoryDiskSpace`;
       - `_mach_absolute_time` needs `NSPrivacyAccessedAPICategorySystemBootTime` (`35F9.1`).

       Prefer removing the API use over declaring it.
   - **App icon.** The 1024×1024 icon has no alpha channel (`sips -g hasAlpha` says no). Uploads with a transparent icon are rejected.
3. **Release behavior test.** Add a UI test class `ReleaseBehaviorTests`. It starts with `#if DEBUG` → `throw XCTSkip("Release only")`. Its one test launches with `-RMCResetState YES -RMCSample YES -RMCScreen map`, and asserts that "Add your first AI" exists and the sample bar doesn't.
   - In `ci.sh`, first uninstall the app from the simulator (`xcrun simctl uninstall <id> <BUNDLE_ID>`) so no earlier state remains.
   - Then run `xcodebuild test -configuration Release -only-testing:<UI-test target>/ReleaseBehaviorTests …` on the same simulator.
   - If unit-test targets that use `@testable import` won't build in Release, add `ENABLE_TESTABILITY=YES` to this one command. It doesn't define `DEBUG`, so the check stays valid.
   - Don't use `strings` for this. Swift keeps literals of 15 bytes or fewer inside instructions, so a missing string proves nothing.
4. **Accessibility audit.** Add a UI test that calls `try app.performAccessibilityAudit()` on:
   - first run;
   - the map (sample);
   - grade;
   - the privacy tab;
   - the request preview;
   - Your data.

   Fix what it finds. Any exclusion needs an issue-handler filter and a one-line reason in DECISIONS.md.
5. **Contrast test** (AppTests). Text pairs must be at least 4.5:1, and AI dot colors at least 3:1 on surface. The reference values (WCAG 2), which the test must reproduce from the v1 9.1 tokens:

   | Pair | Ratio |
   |---|---|
   | text on ground | 16.09 |
   | text on surface | 14.85 |
   | muted on ground | 7.50 |
   | muted on surface | 6.93 |
   | guessText on guessBg | 8.43 |
   | danger on surface | 7.65 |
   | Claude dot on surface | 6.30 |
   | Gemini dot on surface | 6.31 |

   The other AI colors are higher.
6. **Large-text screenshots.** Add `21-grade-large-text`, `22-privacy-large-text` and `23-request-large-text`, each with `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL`. Look at them: no clipped buttons, no overlapping text, and each screen's main action reachable by scrolling.
7. **Done when** every check passes and appears in `report.md`, the Release test and audit pass, and screenshots 21–23 look right.

---

## 8. P4: TestFlight lane
1. **`scripts/testflight-preflight.sh`** (Appendix C) prints which of the four secrets are set, by name only. It also checks that the `.p8` text looks like a key, and that `BUNDLE_ID` isn't the `com.example` placeholder. It exits 1 with a clear message if anything is missing. `testflight.sh` runs it first.
   - Add `scripts/tests/test-preflight.sh`, run by `ci.sh`: preflight fails with no variables set, and passes with fake values (a fake key text containing "BEGIN PRIVATE KEY").
2. **Finish `scripts/testflight.sh`** (v1 14.9):
   - archive as in v1, with `CURRENT_PROJECT_VERSION=$GITHUB_RUN_NUMBER`;
   - `ExportOptions.plist`: `method` app-store-connect, `destination` upload, `signingStyle` automatic, `teamID`, `uploadSymbols` true, `manageAppVersionAndBuildNumber` false;
   - append everything it prints to `build/ci-output/testflight.md`, so it's published with `latest/`, and end with "TestFlight: uploaded build {n}" or "TestFlight: FAILED, see testflight.md".
3. **When to run it.** Run it if `APPLE_SECRETS_ADDED: yes`, or if you can see the secrets exist (`gh api repos/$REPO/actions/secrets --jq '.secrets[].name'`; that may be refused, which is fine).
   - Trigger: `gh api repos/$REPO/actions/workflows/ios.yml/dispatches -X POST -f ref=<your branch> -f 'inputs[testflight]=true'`.
   - If the dispatch is refused, put "Run the iOS workflow with testflight ticked" under "Needs you".
   - Iterate on failures. Common causes and fixes:
     - No profiles, or bundle ID not found: the app record must exist with that bundle ID (`APP_RECORD_CREATED`).
     - Signing permission errors: the API key needs Admin access.
     - Archiving asks for a development certificate: check the authentication flags and `-allowProvisioningUpdates` reach both steps. If it still fails, try archiving unsigned (`CODE_SIGNING_ALLOWED=NO`) and letting the export step sign for distribution; the app has no entitlements. Record what worked.
     - Invalid icon or bundle: fix the asset catalog or Info.plist (P3 checks should catch these first).
     - Missing API declaration (ITMS-91053): fix the privacy manifest (P3).
     - Build number already used: the run number must increase, so re-run rather than re-using a run.
4. **Done when** either a build uploaded (the report has the run URL and build number), or the preflight tests pass and the report lists exactly what Andrew must add.

---

## 9. P5: App Store package
1. **Screenshots.**
   - The standard CI device (iPhone 17 Pro, 1206×2622) gives the 6.3-inch set.
   - When the commit message contains `[appstore]`, `ci.sh` also captures marketing screens into `screenshots-6.9/` on the largest iPhone simulator (6.9-inch, such as iPhone 17 Pro Max). If none exists, create one with `xcrun simctl create` from the newest Pro Max device type and iOS runtime.
   - Check each PNG is 1320×2868, 1290×2796 or 1260×2736 and has no alpha channel (`sips -g pixelWidth -g pixelHeight -g hasAlpha`).
   - Use the sample person only, with the status bar at 9:41.
   - Marketing order:
     1. map
     2. map filtered to Claude
     3. grade
     4. results card
     5. AI privacy facts (ChatGPT)
     6. request preview (NJ)
     7. know your rights
     8. Your data
   - Push one `[appstore]` commit near the end of P5.
2. **Listing text** in `docs/app-store/`, one plain-text file per field, so Andrew can copy each into App Store Connect from his phone. Replace `docs/APP-STORE.md` with a short index pointing there (v1's subtitle was 32 characters, over Apple's 30 limit). Use these drafts, adjusting only if a check fails:

   **`name.txt`:**
   ```
   RememberMeChat
   ```
   **`subtitle.txt`** (30 characters max):
   ```
   What your AIs know about you
   ```
   **`promotional_text.txt`** (170 max):
   ```
   See what each AI says it remembers about you, check it, and ask companies to show or delete your data. Everything stays on your iPhone.
   ```
   **`keywords.txt`** (100 max; no other companies' trademarks):
   ```
   ai,memory,privacy,data,rights,delete,forget,gdpr,ccpa,transparency,chatbot,assistant,profile
   ```
   **`description.txt`** (4,000 max):
   ```
   AI assistants remember things about you. RememberMeChat shows you what they say they remember.

   Copy one prompt into the AI assistants you use, paste their replies back, and see what each one says it remembers, all in one map. You can see which AI knows what, and which facts it guessed rather than heard from you.

   CHECK IT
   Swipe through each fact: That's me, or Not me. See which AI knows you best, and share your results without sharing anything true about yourself.

   FIX IT
   Ask an AI to forget something, follow a short cleanup checklist, then check on your next import whether it stopped reporting it.

   USE YOUR RIGHTS
   Draft a request to see or delete the data a company holds about you, sent to the right email address or form. RememberMeChat cites the privacy law where you live, where there is one, tracks the deadline and reminds you when it's due.

   KNOW WHAT DELETING DOES
   Plain-language, dated summaries of what each AI company keeps, for how long, and what deleting really removes, with links to each company's own pages.

   PRIVATE BY DESIGN
   No account. No servers. RememberMeChat has no internet code, so your data stays on your iPhone, protected by iOS encryption while your iPhone is locked with a passcode. It's open source, so anyone can check.

   What it can't do: it shows what an AI reports when asked, not everything a company stores, and it can't delete anything from a company for you. It helps you ask, then check.

   Not legal advice.
   ```
   **The remaining fields:**
   - `support_url.txt`: `{site}/support/`, or the repo's issues page if SITE is none.
   - `marketing_url.txt`: `{site}/`.
   - `privacy_url.txt`: `{site}/privacy/`, or the GitHub view of `docs/PRIVACY-POLICY.md`.
   - `copyright.txt`: `2026 {COPYRIGHT_HOLDER}`.
   - `review_notes.txt`: v1's review notes, plus "To see every feature without an AI account, tap 'Try a sample person' on the first screen. To test importing, paste any AI assistant's reply to the copied prompt."
   - `app_privacy.md`: the answer "Data Not Collected", with a one-paragraph justification.
   - `age_rating.md`: every content question "None"; no unrestricted web access; no user-generated content shared with others. Expected rating: the lowest (4+).
   - `export_compliance.md`: no non-exempt encryption (only Apple's built-in file protection); `ITSAppUsesNonExemptEncryption` is NO.
   - `category.txt`: Utilities (primary), Productivity (secondary).
3. **`scripts/check-metadata.py`** (run by `ci.sh`) enforces Apple's limits: name ≤ 30 characters, subtitle ≤ 30, promotional text ≤ 170, keywords ≤ 100, description ≤ 4,000. It also fails if the name, subtitle or keywords contain ChatGPT, OpenAI, Claude, Anthropic, Gemini, Google, Grok, xAI, SpaceXSI, Copilot or Microsoft.
4. **Done when** the `[appstore]` run is green with the 6.9-inch set, the metadata check passes, and every file exists.

---

## 10. P6: Public transparency site (GitHub Pages)
Make the app's facts public: what each AI company keeps, what deleting does, and what rights people have. The site also hosts the App Store's support, marketing and privacy URLs.

1. **Generator.** `scripts/build-site.py` uses Python 3's standard library only and writes static HTML to `--out` (default `build/site/`).
   - It reads `services.json` and `jurisdictions.json` from the RMCCore resources, plus page sources in `site/`.
   - It uses relative links only, because the site is served under `/<repo>/`.
   - `--check` builds the site and verifies:
     - every internal link resolves;
     - no page loads anything from elsewhere (no remote `src`, stylesheet or font `href`, or `@import`; outbound `<a>` links are fine);
     - every page has a title, a description meta tag and the CSP meta tag.

   `ci.sh` runs `--check`.
2. **Pages:**
   - **`/`:** what RememberMe is; the three layers ("Its memory", "Its copy of your chats", "Trained models") from `services.json` `general`; the honesty rules; "Coming to the App Store"; a link to the source code.
   - **`/ai/<key>/`** for each service:
     - the memory, their-copy and models texts;
     - controls;
     - how to ask;
     - sources;
     - "Checked {lastVerified}" (the file's date);
     - "Report an outdated fact": a link to a new issue with the `outdated-fact` template, prefilled with the service key.
   - **`/rights/`:** every jurisdiction in plain language, plus "This isn't legal advice".
   - **`/privacy/`:** the privacy policy, rendered from `docs/PRIVACY-POLICY.md` (support headings, paragraphs, lists and links only).
   - **`/support/`:** how to import; troubleshooting (the "Having trouble?" tips and the refusal advice); how to report a problem (GitHub issues). No email address.
   - **`/verify/`:** how to check the privacy claims: the App Privacy Report path; the open-source repo; `scripts/check-privacy.sh` and `scripts/check-binary.sh`; what CI checks on every commit.
3. **Design.**
   - Same tokens as the app: dark ground and surface colors, 44 px tap targets.
   - The system font stack, or the app's OFL fonts copied in. Never a remote font. No company logos.
   - Responsive and readable at 320 px; semantic HTML; a skip link; no JavaScript.
   - CSP meta: `default-src 'self'; img-src 'self' data:; style-src 'self'; font-src 'self'; script-src 'none'; base-uri 'none'; form-action 'none'`.
   - Footer: "This site uses no trackers, cookies or analytics. It's hosted on GitHub Pages, which keeps its own server logs."
4. **Issue template** `.github/ISSUE_TEMPLATE/outdated-fact.yml`, with fields:
   - service (an input with id `service`, so the link can prefill it);
   - what's wrong;
   - the source link;
   - "I checked this on (date)".
5. **Workflow** `.github/workflows/site.yml` (Appendix A).
   - Set its `branches:` filter to the default branch's real name.
   - If your push of a workflow file is refused, put the file in `docs/workflows-to-add/` and add the steps to "Needs you".
   - Enable Pages with `gh api repos/$REPO/pages -X POST -f build_type=workflow`. If that's refused, add "Settings › Pages › Source: GitHub Actions" to "Needs you".
   - Pages only deploys from the default branch, so the site goes live when Andrew merges the PR. Don't try to deploy from your branch.
6. **Done when** `--check` passes in CI, and the only things between the site and going live are the merge and, if needed, Andrew's Pages toggle or workflow file.

---

## 11. P7: Source watchdog and fact re-verification
1. **`scripts/check-sources.py`** uses the standard library only. It:
   - collects every `https://` string in `services.json` and `jurisdictions.json` (services list `{title, url}` objects; jurisdictions list plain URLs, plus complaint links);
   - fetches each with an honest user agent naming the project and REPO_URL, a 20-second timeout, redirects followed, and one retry;
   - classifies each:
     - **ok:** 2xx;
     - **couldn't check:** 401, 403 or 429 (many help centers block scripts; not an error);
     - **broken:** 404, 410, 5xx, or a DNS or TLS failure;
     - **moved:** the final URL is on a different domain;
   - takes the visible text (prefer `main` or `article`, otherwise `body`; drop `script`, `style`, `nav` and `footer`), normalizes whitespace, and hashes it with sha256;
   - compares against the last run's `state.json` on the orphan branch `facts-watch`;
   - writes a markdown report with sections broken, moved, changed ("needs a human look") and couldn't check;
   - creates or updates one open issue titled "Weekly source check" (label `source-check`, created if missing), then pushes the new state.

   Use `gh api` REST calls, not `gh issue`, which needs GraphQL. On the first run (no state yet) nothing is "changed". If a page changes every run for trivial reasons, add it to a commented ignore list in the script.
2. **Workflow** `.github/workflows/facts-check.yml` (Appendix B): weekly, plus manual. Same fallback as P6 if the push is refused. Its pushes use the workflow's own token, so they don't start the iOS workflow.
3. **`docs/FACTS-REVIEW.md`:** the human process for keeping the facts current.
   1. Open the weekly issue.
   2. Read each flagged source.
   3. Update `services.json` or `jurisdictions.json`.
   4. Bump a file's `lastVerified` only after re-checking every entry in it.
   5. Open a pull request. CI rebuilds the app and the site.
4. **Re-verify now, if your web tools work.** Check every claim in both files against its sources.
   - Write `docs/FACTS-EVIDENCE.md`: each claim; the source URL with a supporting paraphrase, or a quote of at most 15 words; and the result (confirmed, changed, or couldn't check).
   - Fix any claim that changed. Bump a file's `lastVerified` only if every claim in it was confirmed today; otherwise leave it and list the unconfirmed ones.
   - If web tools aren't available, say so in the report and leave the dates alone.
5. **Done when** the script passes a unit test against a local `http.server` (no internet) in `--dry-run` mode, the workflow is in place or staged for Andrew, and FACTS-EVIDENCE.md exists (or the report explains why not).

---

## 12. P8: Andrew's checklists (short, exact, phone-friendly)
1. **`docs/REAL-AI-TEST.md`:** testing the master prompt on real AIs.
   - Covers ChatGPT, Claude, Gemini, Grok and Copilot on personal accounts.
   - Steps per AI:
     1. check memory is on (path from `services.json`);
     2. start a new chat;
     3. paste the prompt;
     4. copy the whole reply;
     5. paste it into RememberMe;
     6. note the outcome.
   - A results table: AI, date, outcome (ok, partial, plain list, refusal or error), facts, wrong facts, notes.
   - **Redaction rules** for sharing a reply with Claude Code.

     The redacted copy keeps every structural quirk:
     - fences, chatter, quotes, commas, field names, enum values and line breaks;
     - the number of facts.

     It replaces:
     - every fact's text with a made-up fact of similar length in the same category;
     - every name, place, employer, date and number.

     Raw replies go only in the gitignored `fixtures/real/`. Redacted copies go in `Packages/RMCCore/Tests/RMCCoreTests/Fixtures/real-redacted/<ai>-<YYYY-MM-DD>.txt`.
   - What to tell Claude Code next: a ready-to-paste message.
2. **`docs/DEVICE-TEST.md`:** testing on the iPhone through TestFlight, about 20 minutes. Each step has its expected result:
   - install;
   - first run;
   - sample person;
   - **airplane mode on**: everything works offline;
   - import from one real AI;
   - Troubleshooting shows "Encrypted when your iPhone is locked: Yes";
   - Face ID lock, and the lock again after leaving the app;
   - the app switcher cover;
   - the Mail sheet with an Apple Mail account, the `mailto:` fallback with Gmail only, and Copy;
   - "Send a test reminder in 10 seconds";
   - export a backup to Files, delete everything, restore;
   - share cards to Photos and Messages;
   - the largest text size;
   - a quick VoiceOver pass on Map and Grade;
   - after a few days, Settings › Privacy & Security › App Privacy Report shows no network activity for RememberMe.
3. **`docs/LAUNCH-CHECKLIST.md`:** the ordered path from today to "Ready for Review":
   1. Enroll in the Apple Developer Program (individual, or organization with a D-U-N-S number plus a work email and website on the company's domain).
   2. Create the app record with BUNDLE_ID. If the name is taken, try "RememberMeChat: AI Memory".
   3. Create a Team API key with Admin access.
   4. Add the four repo secrets.
   5. Get a TestFlight build.
   6. Run the device test.
   7. Run the real-AI test; then Claude Code fixes what breaks.
   8. Review the facts (FACTS-REVIEW.md).
   9. Have a lawyer glance at the request letters (v1 10.4 and 10.5).
   10. Paste the listing from `docs/app-store/`.
   11. Add the screenshots.
   12. Answer App Privacy ("Data Not Collected"), age rating and export compliance.
   13. Submit.
   14. After approval, add the App Store link to the site's home page.

   Each step names exactly where to tap.
4. **Done when** all three files exist, every step is concrete, and the redaction rules are clear enough to follow on a phone.

---

## 13. P9: Report, pull request, definition of done
**`docs/PHASE2-REPORT.md`** contains:
1. Start and end time, and hours worked.
2. One line of status per milestone.
3. The latest CI report, pasted in.
4. Links to the screenshots (`ci-results/latest/screenshots/`) and the 6.9-inch set.
5. **"Needs you"**: an ordered list of everything only Andrew can do, including inputs left at their defaults, the Pages toggle, workflow files to add, secrets and TestFlight.
6. Deliberate changes to v1 behavior (link to DECISIONS.md).
7. Blockers (link to BLOCKERS.md).
8. AUDIT.md's remaining medium and low items.
9. Next steps, at most 8 lines.

Then open the pull request into the default branch (v1 14.5), with the report as the body.

**Definition of done:**
- P0–P5 and P8 meet their "Done when" checks. P4 counts as met when the lane is ready and either a build uploaded or only Andrew's Apple setup is missing.
- P6 and P7 meet theirs, or the report says exactly what's left.
- The latest commit on your branch has a green CI report on `ci-results` with fresh screenshots, and you've printed it in this conversation.
- `docs/PHASE2-REPORT.md` is complete and pushed.
- The pull request is open, or the report explains exactly why it couldn't be.

---

## 14. S1: Share extension (only if P0–P9 are done and 2 or more hours remain)
- **Goal:** in any AI app, share the reply to RememberMe. The extension saves it and says "Open RememberMe to review". The next time the app opens, Review shows that reply.
- Build it on a separate branch, `claude/share-extension`, never in the Phase 2 pull request:
  - a Share extension target that accepts plain text;
  - it writes to an App Group container, `group.<BUNDLE_ID>`;
  - the main app checks for a pending import when it becomes active, and opens Review.
- Write the signing implications in a design note: the App Group capability is needed on both app IDs before TestFlight.
- If there isn't time, write `docs/design/share-extension.md` with the plan instead.

---

## Appendix A: `.github/workflows/site.yml`
```yaml
name: Site

on:
  push:
    branches:
      - main # set this to the default branch's name
    paths:
      - "site/**"
      - "scripts/build-site.py"
      - "Packages/RMCCore/Sources/RMCCore/Resources/data/**"
      - "docs/PRIVACY-POLICY.md"
      - ".github/workflows/site.yml"
  workflow_dispatch:

permissions:
  contents: read
  pages: write
  id-token: write

concurrency:
  group: pages
  cancel-in-progress: false

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Check out
        uses: actions/checkout@v4

      - name: Build the site
        run: python3 scripts/build-site.py --out build/site

      - name: Set up Pages
        uses: actions/configure-pages@v5

      - name: Upload the site
        uses: actions/upload-pages-artifact@v4
        with:
          path: build/site

  deploy:
    needs: build
    runs-on: ubuntu-latest
    environment:
      name: github-pages
      url: ${{ steps.deployment.outputs.page_url }}
    steps:
      - name: Deploy to GitHub Pages
        id: deployment
        uses: actions/deploy-pages@v4
```

## Appendix B: `.github/workflows/facts-check.yml`
```yaml
name: Source check

on:
  schedule:
    - cron: "17 13 * * 1"
  workflow_dispatch:

permissions:
  contents: write
  issues: write

jobs:
  check:
    runs-on: ubuntu-latest
    timeout-minutes: 20
    steps:
      - name: Check out
        uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Check every source link
        env:
          GH_TOKEN: ${{ github.token }}
        run: python3 scripts/check-sources.py --state-branch facts-watch --issue-label source-check
```

## Appendix C: `scripts/testflight-preflight.sh`
```bash
#!/usr/bin/env bash
# Checks that a TestFlight upload has what it needs. Prints names only, never secret values.
set -uo pipefail
cd "$(dirname "$0")/.."
missing=0
for name in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8 APPLE_TEAM_ID; do
  if [ -n "${!name:-}" ]; then echo "- $name: set"; else echo "- $name: MISSING"; missing=1; fi
done
if [ -n "${ASC_KEY_P8:-}" ] && [[ "$ASC_KEY_P8" != *"BEGIN PRIVATE KEY"* ]]; then
  echo "- ASC_KEY_P8 doesn't look like a .p8 key. Paste the whole file, including the BEGIN and END lines."
  missing=1
fi
bundle="$(grep -E '^[[:space:]]*BUNDLE_ID:' project.yml | head -1 | awk '{print $2}' | tr -d "\"'")"
echo "- BUNDLE_ID: ${bundle:-not found}"
case "$bundle" in
  ""|com.example.*) echo "- BUNDLE_ID is missing or still the com.example placeholder."; missing=1 ;;
esac
if [ "$missing" -eq 0 ]; then echo "Preflight passed."; else echo "Preflight failed. See the lines above."; fi
exit "$missing"
```
Adapt the `BUNDLE_ID` lookup if `project.yml` stores it differently.

## Appendix D: the `/goal` line (Andrew sends this to start)
```
/goal Carry out PHASE2-PROMPT.md (repo root or docs/). Read it in full, plus docs/OVERNIGHT-PROMPT.md and docs/OVERNIGHT-REPORT.md, and follow section 0. The goal is met when section 13's definition of done holds: P0–P5 and P8 meet their checks (P4 counts as met when the TestFlight lane is ready and either a build uploaded or only Andrew's Apple setup is missing); P6 and P7 meet theirs or the report says exactly what's left; the latest commit on the working branch has a green CI report on ci-results with fresh screenshots that you've printed here; docs/PHASE2-REPORT.md is complete and pushed; and the pull request is open, or the report explains exactly why it couldn't be. Record blockers in docs/BLOCKERS.md and keep going rather than stopping. Stop after 10 hours of work, once the report is done.
```
