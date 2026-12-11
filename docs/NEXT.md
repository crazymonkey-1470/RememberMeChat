# Next: after launch

Ideas and fixes waiting on evidence or on a later version. **Built** marks what's now on the branch for the build after build 2 (Andrew asked for every idea here to be built, Dec 10; DECISIONS, 18:08 and the entry after it). Build 2 itself has none of it except the prompt links and Muse.

## Prompt and parser
**Built:** prompt v2 names "any memory summary", "memory summary" and "summary" map to saved memory, Check its settings splits a pasted paragraph into sentences, and the ChatGPT path reads "Settings › Memory, or Settings › Personalization › Memory in older versions".
- **ChatGPT's memory summary.** ChatGPT shows a written summary about you under Settings › Memory (Andrew, Dec 10). The master prompt asks for "saved memories, custom instructions, past chats you can reference, and this conversation" but never names the summary, so ChatGPT may leave it out. In the real-AI test, compare the summary with what was imported. If it's missing, name it in the prompt.
- **A "memory summary" source is mislabeled.** `FieldValues.sourceTable` (`Mapping.swift`) doesn't know "memory summary" or "summary", so such a fact falls back to "this chat". Map them to saved memory. Two lines; goes in the next build either way.
- **Pasting the summary into Check settings.** `SettingsPaste.lines` takes one memory per line, so a summary written as paragraphs comes in as a few long items. Split it into sentences.
- **The ChatGPT page's path.** `services.json` says Settings › Personalization › Memory; Andrew sees Settings › Memory. Check it in the facts review and update it, with what the summary screen lets you do (edit, delete).

## Current picture vs. old one-offs (Andrew's idea, Dec 10)
**Problem:** an AI's memory mixes lasting facts ("works in marketing") with one-off details from months ago ("asked about a lasagna recipe once"). The map shows them all alike, so it feels random rather than personal.

**Don't hide the old ones.** The forgotten, months-old detail an AI still keeps is often exactly what someone wants to find and delete. Split the map in two instead: **"Who it thinks you are"** (lasting and recent facts) first, and **"Old and one-off things it still keeps"** as a cleanup list, with Forget one tap away.

**Three signals, strongest first:**
1. **The app's own dates (reliable, no prompt change).** Every import is dated. A fact an AI reports again in a later import is current; one it stops reporting has faded. The forget tracker already compares imports ("came back"). Extend that to a "last reported" date per fact. Also count the user's "Out of date" grades.
2. **How often it came up (from the AI).** Add an optional field to the prompt, e.g. `"mentions": "once | a few times | often"`. One mention plus old means a one-off.
3. **When (from the AI, least reliable).** An optional `"when": "this month | this year | older | unknown"`. AIs often don't know when a memory was made, so "unknown" has to be fine, and signal 1 outranks it.

**Built:** You › All facts splits the two lists with search on top, using signals 2 and 3 (`mentions`, and `since` as a month rather than "this month / this year"): came up once and 6+ months old, or 18+ months old and not "often" (`Freshness.swift`). A fact with no date stays current. **Not built:** signal 1 (the app's own last-reported dates); What changed shows what a fresh reply dropped instead.

**Order:** signal 1 first: it needs no prompt change and works with every reply already saved. Then signals 2–3 once the real-AI test shows what ChatGPT, Claude and Gemini can actually say about frequency and dates. The parser must keep accepting replies without the new fields. Grading would show current facts first; the results card stays the same.

## Grade the guesses (Andrew's idea, Dec 10)
**Idea:** grading should be about what the AIs *guessed*, not about what you told them. The map and the data keep everything; only grading changes.

**Why it's right:** a told fact is usually right by definition, so swiping through those is slow and dull. The guesses are where the AIs are wrong and where it feels personal ("how well does it read me?"). In the sample person, all three facts graded wrong are guesses (`SamplePerson.applyGradingScenario`).

**Two things the told facts still catch, so keep a short optional pass for them:**
- **Mislabeled "told it".** The AI decides what's "stated", and it can be wrong. "Right, but I never told it" catches the creepiest case: an AI claiming you said something you never said. That fact then counts as a guess.
- **Out of date.** Old jobs and old cities are usually things you told it. Marking them feeds Forget and the "old and one-off" list above.

**Proposal:**
1. **Round 1, "Its guesses"**: swipe only the facts any AI marked inferred: right, wrong, out of date. This is the headline score, e.g. "ChatGPT guessed 5 things about me. 3 were wrong."
2. **Round 2, optional, "What it says you told it"**: a list, not swipes. Tap only what's wrong, out of date or "I never told it"; everything else counts as fine.
3. **Results card**: guess accuracy, plus how many things an AI claimed you told it that you didn't. Still numbers only.
4. **No guesses at all** is a result too: "Claude didn't guess anything; it only repeated what you told it."

**Touches:** `Vault.gradeDeck()` (`Score.swift`), the Grade screen, the results card, the sample grading scenario, the UI tests and the App Store screenshot 03 caption ("Check every fact"). Version 1.1, together with the current-vs-old split, since both change grading and results.

**Built:** Round 1 is the guess deck; Round 2 is an optional list with a mark menu under "You've checked every guess"; each AI's line shows "ChatGPT guessed 2 things about you. 1 was wrong."; the results card leads with the guesses. "Right, but I never told it" shows only for a fact an AI says you told it. **Still to do:** the App Store screenshot 03 caption, with the retake.

## Add an AI: after pasting a long reply (Andrew, Dec 10, from using the TestFlight build)
- **A jump-to-button.** After pasting, the reply fills the screen and the "Add to map" button is far below. Show a button that scrolls straight to it (or keep it pinned at the bottom).
- **A short notice** that reading a long reply can take a moment.

**Built:** once there's a reply, "Add to my map" is pinned at the bottom, above the keyboard and the tab bar, with the notice for replies over 20 KB. For an AI already on the map, the Add screen offers the Get more prompt.

## A bigger map and a "page of pages" tab (Andrew, Dec 10)
**Idea:** let the Map screen be only the map: bigger and fuller, with the connections easier to see. Move everything else to one tab of tiles, like ChatGPT's app menu, which is a page of pages:
- **Profile:** its own page, dressed up to look like the profile the AI keeps on you.
- **Privacy:** moves here instead of being its own tab.
- **Settings:** the app's settings.

**Today:** the tabs are Map, Grade, Add an AI and Privacy (Privacy appears after the first result). Profile is a sheet opened from the Map, and settings live in the Your Data sheet behind the gear on the Map.
**Result:** four tabs: Map, Grade, Add an AI and the new tile tab (name to pick, e.g. "You"). The map gets the room the profile button and gear take now.
**Touches:** `RootView` tabs, `MapScreen`/`MapHero`, `ProfileSheet` (becomes a page), `PrivacyScreen`, `YourDataSheet`, the UI tests that open these, and App Store screenshots 01, 02, 06, 07 and 08 (retake).

**Built:** the tab is "Profile" (it was "You" until Andrew renamed it on Dec 10): Profile, Timeline, Sensitive things, Which AI knows you best, All facts, What changed, Privacy and Settings. It shows once there's a map. The map fills the free height (stretched up to 1.45× its usual height), and a picked topic's lines are brighter. **Still to do:** retake the App Store screenshots for the build that has this.

## Add Meta AI (Andrew, Dec 10)
**Update Dec 10:** Andrew meant **Muse**, Meta's personal agent app (not the Meta AI assistant), and it's now in build 2 as a sixth AI (DECISIONS, 17:20). The Meta AI assistant below is still not in the app.
**Idea:** add Meta's assistant as a sixth AI. Meta AI runs on Meta's own Muse Spark model (out April 2026) in the Meta AI app, on meta.ai, and inside WhatsApp, Instagram, Facebook and Messenger.
**Name it "Meta AI"**, not "Muse": the app lists products (ChatGPT, Claude, Gemini, Grok, Copilot), not models. Plain text only, no logo.
**Today:** a Meta AI reply can still be added under "Other".
**Work:** mostly data. Add a `meta` entry to `services.json` (memory and settings path, what it keeps, deletion and training pages, sources, color, `matchOrder`), add it to the choices in `AddAIScreen.swift`, and let the weekly source check watch its pages. Before writing anything, check Meta's own help pages for where memory lives and how to delete it, as was done for the other five.
**Get what Meta knows, not only what Meta AI remembers (Andrew, Dec 10).** Three layers, and the app can reach the first two:
1. **Meta AI's own memory**: what the master prompt already asks for.
2. **What it pulls from linked Facebook and Instagram accounts** (through Accounts Center): profile details and things liked or engaged with. The prompt has no source for this today. Add a source like `linked_accounts` (Gemini's Google-apps personalization would use it too) and ask for it by name. This is a prompt change, so it waits for the real-AI tests and Andrew's OK.
3. **Meta's wider profile**: the ad interests it has built. Meta AI won't list these and the app can't fetch them (no network code). The Meta entry should point to where they're visible (Accounts Center › Ad preferences, and Download your information) and say plainly that this layer isn't on the map.
**Say it in the Meta entry:** since Dec 16, 2025, Meta uses Meta AI chats to personalize ads and content across its apps, with no opt-out except not using Meta AI (not in the EU, UK or South Korea; sensitive topics excluded, Meta says). Verify against Meta's own pages before shipping.

## Test finding: "0 in common" between Claude and ChatGPT (Andrew's real test, Dec 10)
**Cause:** on import, facts from two AIs join only when their wording is the same after lowercasing and dropping punctuation (`Normalize.factKey`, used in `Vault.apply`). Real replies word the same fact differently (made-up example: "Moved to Denver in 2024" vs "Lives in Denver, Colorado"), so nothing joins and "in common" shows 0. The sample person words its shared facts identically, which is why the tests and screenshots never showed this.
**The fix that exists today is buried:** gear › Your data › Tidy up duplicates (copy a prompt into any AI, paste its reply, Merge). Few people will find it.
**Fix (next build):** when 2+ AIs are in and "in common" is 0 or low, show "These may say the same things in different words. Tidy up duplicates" on the map, opening that flow. Don't auto-merge by word overlap: `FactMatch` leans toward matching on purpose, and merging needs the opposite.

**Built:** the nudge on the map and a link on the result screen, with 2+ asked AIs, 10+ facts and 5% or less in common, until a merge is done. They open Your data at Tidy up duplicates.

## When it learned what: a timeline you can play (Andrew, Dec 10)
**Idea:** show when each AI started knowing each thing about you, so people see it learn more and more over time. Interactive and fun, not a dry list.
**The catch, said plainly:** the app only knows when *you* imported a reply. It doesn't know when the AI learned a fact. Two ways to get that:
1. **Ask the AI.** **Done Dec 10 (Andrew's OK):** the prompt asks for `since` (`YYYY-MM`, `YYYY` or `unknown`) and the app keeps it per AI (`FactSource.since`), shown only on the fact sheet for now. Past-chat facts often carry a date; saved memories often don't. Label every date "the AI's estimate". The current-vs-old idea above can use it too.
2. **The app's own history.** Each re-import is dated, so repeat users see real growth ("ChatGPT knew 40 things in March, 85 now"). Accurate, but empty on day one.
**Visual ideas:**
- **A time slider on the map:** drag it and the map fills in, month by month, as each AI learns things. The strongest one.
- **A stacked area chart** of facts over time by category (Swift Charts, built into iOS, so no package), tap a month to see what it learned then.
- **A results-card line** worth sharing: "Claude learned 30 things about me in 2026".

**Built:** the map's time slider (drag, or press play; "Now" includes facts with no date), and You › Timeline: a line per AI of how many things it says it knew by each month (a line chart rather than a stacked area by category, since the question is "which AI learned what when"), a readout, a table, the "learned the most" line (on the page, and on the results card when the AIs gave dates this year) and "Your check-ins", the app's own record of each full reply.

## Test finding: "Open Grok" doesn't load the prompt (Andrew's test, Dec 10)
**Done for build 2:** Grok, Copilot and Gemini links added (DECISIONS, 17:20). Check each on the phone.
**Why:** by design today. Only ChatGPT and Claude get the prompt in the link (`PromptLink.prefill`); Grok, Gemini and Copilot open their website and rely on the copied prompt.
**Fix:** grok.com reads a prompt from `?q=` like ChatGPT (`https://grok.com/?q=…`), going by user reports; xAI doesn't document it. Add `"grok": "https://grok.com/?q="` to `PromptLink.prefill` and its test. If the Grok iPhone app drops it, nothing is lost: the prompt is still copied, and the help line already says "If the prompt isn't there, paste it." Check on the phone. Check Copilot (`?q=`) the same way; Gemini has no known link for it.

## Test finding: Grok gave 42 facts, Gemini 2 (Andrew's real test, Dec 10)
**Built:** the Get more prompt (Add an AI and the result screen) and "connected apps" in prompt v2.
- **Grok** looks things up in past chats when asked, rather than keeping one full list, so one reply returns a slice. Asking topic by topic gets more. Idea: a "Get more" follow-up prompt in the app that asks for the full list again plus what it missed, by topic (a full list replaces the last import, which is what we want).
- **Gemini's** saved memory is small; what it knows from Google Search, Gmail and YouTube comes through Personal Intelligence › Connected apps, which the prompt never asks about. Idea: name "connected apps" in the prompt with a new source value (Meta's linked Facebook and Instagram accounts would use it too). Prompt change: needs Andrew's OK.

## Grade: a bigger card to swipe (Andrew, Dec 10, from the TestFlight build)
**Idea:** make the grading card bigger so swiping right (yes) and left (no) is easier.
**Today:** the card area is at least 260 pt tall (`GradeScreen`, `.frame(minHeight: 260)`), and a swipe counts after 70 pt.
**Proposal:** let the card take most of the free height on the screen, so the whole middle of the screen is the thing you swipe. Tint it green or red with "Yes" or "No" as it moves, so you can see which way it will go before you let go. Keep the buttons and VoiceOver actions as they are. Retake App Store screenshot 03.

**Built:** the card is half the screen's height (at least 300 pt), and it tints green with "Right" or red with "Wrong", the words on the buttons, as it moves. **Still to do:** the screenshot 03 retake.
