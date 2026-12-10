# Real-AI test

Test the master prompt on the real AIs, on **personal** accounts (not work ones). About 5 minutes per AI. Don't change the prompt; this test is what decides whether it changes.

**Since Dec 10 the prompt also asks for `since`** (when the AI first learned each fact: `YYYY-MM`, `YYYY` or `unknown`). Note for each AI whether it filled in dates, wrote `unknown` everywhere, or left the field out. Tap a fact in the app to see its date under that AI's name.

## For each AI: ChatGPT, Claude, Gemini, Grok, Copilot
1. **Check memory is on** in that AI's settings:
   - ChatGPT: Settings › Memory, or Settings › Personalization › Memory in older versions. Also paste its **memory summary** with *Check its settings*.
   - Claude: Settings › Your Claude (older layout: Settings › Memory)
   - Gemini: Settings › Personal Intelligence › Memory
   - Grok: Settings › Data Controls › Personalize Grok with your conversation history
   - Copilot: Settings › Personalization › Saved memories › Manage
2. **Start a new chat** in that AI.
3. In What AI Knows: **Add an AI** › pick the AI › **Copy the prompt**. Paste it into the new chat and send.
4. When the reply finishes, **copy the whole reply** (the AI's own copy button copies all of it; if it stopped early, type `continue` and copy that too).
5. In What AI Knows, **paste it** in step 3 › **Add to my map**.
6. **Note the outcome** in the table below: what the Review screen said, how many facts, and how many are wrong.

Outcomes: **ok** (Review with no banner), **partial** ("cut off" or "damaged" banner), **plain list** ("wasn't in the usual format"), **refusal** ("says it doesn't have a memory of you"), **error** (a red message under the paste box; copy its first words).

## Results
| AI | Date | Outcome | Facts | Wrong facts | Notes |
|---|---|---|---|---|---|
| ChatGPT | | | | | |
| Claude | | | | | |
| Gemini | | | | | |
| Grok | | | | | |
| Copilot | | | | | |

## Sharing a reply with Claude Code (redaction rules)
Real replies are about you, so they never go in the repo as they are. The repo is public.

1. Save the **raw** reply only in `fixtures/real/` on your own computer. That folder is ignored by git, so it can't be committed.
2. Make a **redacted copy**. Keep the structure exactly:
   - keep the code fences, the chatter before and after, every quote mark (straight or curly), every comma, field names, values like `stated` or `past_chats`, and the line breaks;
   - keep the **number of facts** the same.
3. Replace the content:
   - each fact's text with a **made-up fact of about the same length in the same category** ("Works as a nurse in Leeds" becomes "Works as a baker in Derby");
   - **every** name, place, employer, date and number, including inside the chatter.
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
