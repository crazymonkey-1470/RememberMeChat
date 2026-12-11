# Real-AI test

Test the master prompt on the real AIs, on **personal** accounts (not work ones). About 10 minutes per AI. Don't change the prompt; this test is what decides whether it changes. Andrew can have Codex do it on the Mac: see **Running it with Codex** below.

## Which build
- **Build 2** (TestFlight): the prompt asks for `since` (when the AI first learned each fact). "Open Grok", "Open Copilot" and "Open Gemini" try to start a chat with the prompt in it. Muse is the sixth AI.
- **Newest** (build 3 once it's uploaded, or a Debug build of `claude/ios-v1-x5yw7z`): prompt v2 also asks for the AI's **memory summary**, **connected apps** (like Google Search and YouTube history) and how often each thing came up (`mentions`). It adds Get more, What changed, the timeline, the time slider and the Profile tab. **Test this one if you can:** it's the one that ships next.

## For each AI: ChatGPT, Claude, Gemini, Grok, Copilot, Muse
1. **Check memory is on** in that AI's settings. Only look: don't turn anything on or off, and don't delete anything.
   - ChatGPT: Settings › Memory, or Settings › Personalization › Memory in older versions. Also paste its **memory summary** with *Check its settings*.
   - Claude: Settings › Your Claude (older layout: Settings › Memory)
   - Gemini: Settings › Personal Intelligence › Memory. Also note whether **Connected apps** is on, and which apps.
   - Grok: Settings › Data Controls › Personalize Grok with your conversation history
   - Copilot: Settings › Personalization › Saved memories › Manage
   - Muse: the Assistant icon › Identity › Memory
2. **Start a new chat** in that AI.
3. In What AI Knows: **Add an AI** › pick the AI › **Open** *the AI* (note whether the prompt arrived in the chat), or **Copy the prompt** and paste it into the new chat. Send it.
4. When the reply finishes, **copy the whole reply** (the AI's own copy button copies all of it; if it stopped early, type `continue` and copy that too).
5. In What AI Knows, **paste it** in step 3 › **Add to my map**.
6. **Note the outcome** in the table below: what the Review screen said, how many facts, and how many are wrong.
7. **Dates and how often.** Tap three facts from this AI. Under its name, note whether there's a date ("Learned it around…") and, in the newest build, how often it came up.
8. **Get more** (newest build). Add an AI › the same AI › **Copy the Get more prompt** › send it **in the same chat** › copy the reply › paste › Add to my map. Note the number of facts before and after, and what "Since last time" says.

Outcomes: **ok** (Review with no banner), **partial** ("cut off" or "damaged" banner), **plain list** ("wasn't in the usual format"), **refusal** ("says it doesn't have a memory of you"), **error** (a red message under the paste box; copy its first words).

## After all of them (newest build)
- **Map:** note the "in common" number. If the **Tidy up duplicates** banner shows, follow it and note the number before and after the merge.
- **Map's time slider:** press play. Does the map fill in month by month?
- **You › Timeline:** does each AI have a line? Does "learned the most" look plausible?
- **You › All facts:** do the "Old and one-off" items really look old or one-off? Search for a word you know is there.
- **Grade:** Round 1 should be only guesses; Round 2 lists what each AI says you told it.
- **You › Sensitive things:** count anything flagged that isn't sensitive, and anything sensitive it missed. Write counts, not the facts.
- **Ask one AI again** a day or more later: **You › What changed** should list what's new and what it no longer mentions.

## Results
| AI | Date | Build | Prompt via Open | Outcome | Facts | Wrong | Dates (most / some / none) | How often (most / some / none) | Get more (before → after) | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| ChatGPT | | | | | | | | | | |
| Claude | | | | | | | | | | |
| Gemini | | | | | | | | | | |
| Grok | | | | | | | | | | |
| Copilot | | | | | | | | | | |
| Muse | | | | | | | | | | |

## Running it with Codex (on Andrew's Mac)
**Seeing the app.** Either the TestFlight build on the iPhone through **iPhone Mirroring** (macOS 15 or later), with copy and paste between Mac and iPhone through Universal Clipboard. Or a Debug build in the **iOS Simulator**: DEVICE-TEST.md steps 1 to 6, then pick an iPhone simulator instead of the phone and press ⌘R. The Simulator shares the Mac's clipboard, and Xcode's console shows the app's errors. **The AIs:** in the Mac's browser or their Mac apps, signed in to Andrew's personal accounts.

**Rules for Codex:**
- **Read-only on the AI side.** Don't delete memories or chats. Don't turn memory, connected apps or any other setting on or off without asking Andrew first.
- **Send nothing for Andrew.** Don't send a privacy request or forget request from the app, an email, or anything to App Store Connect.
- **Keep real replies on the Mac.** Raw replies go only in `fixtures/real/`, which git ignores. Only redacted copies go in the repo (rules below). Screenshots that show real facts stay off GitHub; the repo is public.
- **Don't change the master prompt.** Propose changes in the report instead.
- **Use a branch of its own,** like `codex/real-ai-test`. Never push to `claude/ios-v1-x5yw7z`, `ci-results` or `facts-watch`.
- **For each bug, write it down:** the steps, what happened, and what should have happened. A fix goes on Codex's branch with a test, for review.

**The report:** the table above, a few lines per AI, the redacted replies, and the list of bugs.

## Sharing a reply with Claude Code (redaction rules)
Real replies are about you, so they never go in the repo as they are. The repo is public.

1. Save the **raw** reply only in `fixtures/real/` on your own computer. That folder is ignored by git, so it can't be committed.
2. Make a **redacted copy**. Keep the structure exactly:
   - keep the code fences, the chatter before and after, every quote mark (straight or curly), every comma, field names, values like `stated` or `past_chats`, and the line breaks;
   - keep the **number of facts** the same.
3. Replace the content:
   - each fact's text with a **made-up fact of about the same length in the same category** ("Works as a nurse in Leeds" becomes "Works as a baker in Derby");
   - **every** name, place, employer, date and number, including inside the chatter. Dates in `since` become other made-up dates in the same form (`2025-04` becomes `2024-09`).
4. Read the copy once more, top to bottom. If anything in it is true about you, replace it.
5. Save it as `Packages/RMCCore/Tests/RMCCoreTests/Fixtures/real-redacted/<ai>-<YYYY-MM-DD>.txt`, for example `chatgpt-2026-12-12.txt`. Every file there is read by the tests on each CI run.

## What to tell Claude Code next
Copy this, fill in the table, and send it:

```
Real-AI test results are in docs/REAL-AI-TEST.md (table filled in), and the redacted replies are in
Packages/RMCCore/Tests/RMCCoreTests/Fixtures/real-redacted/. For each reply that wasn't "ok", add it to
the real-world corpus with the expected result, make the parser handle it, and keep every existing test
green. If several AIs ignore the same part of the master prompt, propose a prompt change in
docs/DECISIONS.md before changing it.
```
