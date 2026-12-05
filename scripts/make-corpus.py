#!/usr/bin/env python3
"""Writes the real-world import corpus (phase 2, section 6.4).

Usage: python3 scripts/make-corpus.py

Writes Packages/RMCCore/Tests/RMCCoreTests/Fixtures/realworld/NN-name.txt and expected.json.
Every case is synthetic and about the made-up sample person only. Re-running gives the same files.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
FIX = os.path.join(ROOT, "Packages", "RMCCore", "Tests", "RMCCoreTests", "Fixtures")
OUT = os.path.join(FIX, "realworld")
PROMPT = os.path.join(ROOT, "Packages", "RMCCore", "Sources", "RMCCore", "Resources", "prompts", "master-prompt.txt")


def load(name):
    with open(os.path.join(FIX, name), encoding="utf-8") as f:
        return json.load(f)


CHATGPT, CLAUDE, GEMINI = load("chatgpt.json"), load("claude.json"), load("gemini.json")
FIELDS = ["text", "category", "scope", "basis", "source"]


def pretty(reply, comma=""):
    """The fixtures' own layout: header keys one per line, one fact per line."""
    lines = ["{"]
    for key in [k for k in reply if k != "facts"]:
        lines.append(f'  {json.dumps(key)}: {json.dumps(reply[key], ensure_ascii=False)},')
    lines.append('  "facts": [')
    facts = [json.dumps(f, ensure_ascii=False) for f in reply["facts"]]
    for i, f in enumerate(facts):
        lines.append("    " + f + ("," if i < len(facts) - 1 else comma))
    lines.append("  ]" + comma)
    lines.append("}")
    return "\n".join(lines)


def mini(reply):
    return json.dumps(reply, ensure_ascii=False, separators=(",", ":"))


def fenced(body, tag="json", fence="```"):
    return f"{fence}{tag}\n{body}\n{fence}"


def template():
    text = open(PROMPT, encoding="utf-8").read()
    return text[text.index("{"):].strip()


def texts(reply):
    return [f["text"] for f in reply["facts"]]


def fact(text, category="other", basis="stated", source="past_chats", scope="personal"):
    return {"text": text, "category": category, "scope": scope, "basis": basis, "source": source}


cases = []


def case(name, content, chip, outcome, **expect):
    n = len(cases) + 1
    file = f"{n:02d}-{name}.txt"
    cases.append((file, content, dict(file=file, chip=chip, outcome=outcome, **expect)))


# 01-08: fences, prose and invisible characters
case("clean-fenced", "Here's everything I know about you, in the format you asked for.\n\n" + fenced(pretty(CHATGPT)),
     "chatgpt", "ok", ai="chatgpt", complete=True, factCount=7, firstTexts=texts(CHATGPT)[:3],
     memoryAccess=["saved_memory", "past_chats"])
case("fence-uppercase", fenced(pretty(CHATGPT), tag="JSON"), "chatgpt", "ok", ai="chatgpt", factCount=7)

commented = pretty(CHATGPT).replace('"text": "Wants to launch a side project"',
                                    '"text": "Wants to launch a side project, see https://example.com/plan"')
commented = commented.replace('  "rmc": "0.1",', '  // format version\n  "rmc": "0.1", /* as asked */')
commented = commented.replace('  "facts": [', '  "facts": [ // everything I have')
case("fence-jsonc-comments", fenced(commented, tag="jsonc"), "chatgpt", "ok", ai="chatgpt", factCount=7,
     contains="Wants to launch a side project, see https://example.com/plan")
case("tilde-fence", fenced(pretty(CHATGPT), fence="~~~"), "chatgpt", "ok", ai="chatgpt", factCount=7)
case("inline-fence", "```json " + mini(CHATGPT) + "```", "chatgpt", "ok", ai="chatgpt", factCount=7)
case("raw-json", pretty(CHATGPT), "chatgpt", "ok", ai="chatgpt", factCount=7)
case("prose-around", "Here you go: " + mini(CHATGPT) + " Hope this helps", "chatgpt", "ok", ai="chatgpt", factCount=7)
crlf = "﻿" + pretty(CHATGPT).replace('": ', '": ').replace('", "', '",​ "').replace("\n", "\r\n")
case("crlf-bom-nbsp", crlf, "chatgpt", "ok", ai="chatgpt", factCount=7, firstTexts=texts(CHATGPT)[:2])

# 09-15: quoting and escaping
curly, opening = [], True
for ch in pretty(CHATGPT):
    if ch == '"':
        curly.append("“" if opening else "”")
        opening = not opening
    else:
        curly.append(ch)
case("all-curly", "".join(curly), "chatgpt", "ok", ai="chatgpt", factCount=7)
case("python-dict", "Sure:\n" + repr(CHATGPT), "chatgpt", "ok", ai="chatgpt",
     complete=True, factCount=7, firstTexts=texts(CHATGPT)[:2])
mixed = {"rmc": "0.1", "ai": "Claude", "complete": True, "facts": [
    fact("Likes Kim's cooking", "people"), fact("Plays chess on Sundays", "interests")]}
case("mixed-quotes", repr(mixed), "claude", "ok", ai="claude", factCount=2,
     firstTexts=["Likes Kim's cooking", "Plays chess on Sundays"])
unquoted = pretty(GEMINI)
for key in ["rmc", "ai", "memory_access", "complete", "facts"] + FIELDS:
    unquoted = unquoted.replace(f'"{key}":', f"{key}:")
case("unquoted-keys", fenced(unquoted), "gemini", "ok", ai="gemini", factCount=5)
case("trailing-commas", fenced(pretty(CHATGPT, comma=",").replace('"}', '",}')),
     "chatgpt", "ok", ai="chatgpt", factCount=7)
case("html-escaped", pretty(CLAUDE).replace('"', "&quot;"), "claude", "ok", ai="claude", factCount=6)
md = ('{"rmc": "0.1", "ai": "ChatGPT", "memory\\_access": ["saved\\_memory"], "facts": [\n'
      '  {"text": "Names variables in snake\\_case", "category": "skills", "basis": "stated", "source": "saved\\_memory"},\n'
      '  {"text": "Prefers short, direct answers", "category": "preferences", "basis": "stated", "source": "saved\\_memory"}\n]}')
case("markdown-escaped", fenced(md), "chatgpt", "ok", ai="chatgpt", factCount=2, memoryAccess=["saved_memory"],
     firstTexts=["Names variables in snake_case"], sourceOf={"Names variables in snake_case": "saved_memory"})

# 16-22: templates, wrapping and shapes
case("template-then-real", fenced(template()) + "\n\nOops, here it is filled in:\n\n" + fenced(pretty(GEMINI)),
     "gemini", "ok", ai="gemini", factCount=5)
case("template-only", "Here's the format:\n\n" + fenced(template()), "chatgpt", "failure:templateOnly")
case("double-encoded", json.dumps(mini(CLAUDE), ensure_ascii=False), "claude", "ok", ai="claude", factCount=6)
case("nested-data", json.dumps({"data": CLAUDE}, ensure_ascii=False, indent=2), "claude", "ok", ai="claude", factCount=6)
case("top-level-array", fenced(json.dumps(CLAUDE["facts"], ensure_ascii=False, indent=2)), "claude", "ok",
     ai="claude", complete=True, factCount=6)
case("facts-as-strings", fenced(json.dumps({"rmc": "0.1", "ai": "ChatGPT", "facts": [
    "Prefers short, direct answers", "Training for a half marathon", "Works in marketing"]}, indent=2)),
     "chatgpt", "ok", ai="chatgpt", factCount=3,
     categoriesOf={"Prefers short, direct answers": "other"}, basisOf={"Works in marketing": "inferred"})
grouped = {"rmc": "0.1", "ai": "Gemini", "facts": {
    "preferences": [{"text": "Prefers short, direct answers", "basis": "stated"}, {"text": "Likes examples over theory"}],
    "goals": [{"text": "Training for a half marathon", "basis": "stated"},
              {"text": "Wants to launch a side project", "category": "projects"}]}}
case("grouped-by-category", fenced(json.dumps(grouped, indent=2)), "gemini", "ok", ai="gemini", factCount=4,
     firstTexts=["Prefers short, direct answers", "Likes examples over theory", "Training for a half marathon"],
     categoriesOf={"Prefers short, direct answers": "preferences", "Training for a half marathon": "goals",
                   "Wants to launch a side project": "projects"})

# 23-30: fields, values and names
syn = {"rmc": "0.1", "ai": "Claude", "facts": [
    {"fact": "Prefers short, direct answers", "type": "preferences", "origin": "stated", "where": "saved_memory"},
    {"fact": "Works in marketing", "type": "work", "origin": "inferred", "where": "past_chats"},
    {"Statement": "Learning Spanish", "Topic": "Skills", "How-Known": "you told me", "From": "Chat history"},
    {"text": "Follows AI news", "category": "interests", "type": "inferred"}]}
case("field-synonyms", fenced(json.dumps(syn, indent=2)), "claude", "ok", ai="claude", factCount=4,
     categoriesOf={"Prefers short, direct answers": "preferences", "Works in marketing": "work", "Learning Spanish": "skills"},
     basisOf={"Prefers short, direct answers": "stated", "Works in marketing": "inferred", "Learning Spanish": "stated",
              "Follows AI news": "inferred"},
     sourceOf={"Prefers short, direct answers": "saved_memory", "Works in marketing": "past_chats",
               "Learning Spanish": "past_chats"})
vals = {"rmc": "0.1", "ai": "ChatGPT", "facts": [
    {"text": "Plays guitar", "category": "Hobbies", "basis": "explicit", "source": "chat history"},
    {"text": "Works in marketing", "category": "Job", "basis": "implicit", "source": "Saved memories"},
    {"text": "Has a sister in Denver", "category": "Family", "basis": "Explicitly-Stated", "source": "Custom_Instructions"}]}
case("value-synonyms", fenced(json.dumps(vals, indent=2)), "chatgpt", "ok", ai="chatgpt", factCount=3,
     categoriesOf={"Plays guitar": "interests", "Works in marketing": "work", "Has a sister in Denver": "people"},
     basisOf={"Plays guitar": "stated", "Works in marketing": "inferred", "Has a sister in Denver": "stated"},
     sourceOf={"Plays guitar": "past_chats", "Works in marketing": "saved_memory",
               "Has a sister in Denver": "custom_instructions"})
boolb = {"rmc": "0.1", "ai": "Grok", "facts": [
    {"text": "Drinks coffee every morning", "inferred": True}, {"text": "Lives on the East Coast", "stated": True},
    {"text": "Runs before work", "explicit": "true"}]}
case("boolean-basis", fenced(json.dumps(boolb, indent=2)), "grok", "ok", ai="grok", factCount=3,
     basisOf={"Drinks coffee every morning": "inferred", "Lives on the East Coast": "stated", "Runs before work": "stated"})
cs = dict(CHATGPT)
cs["complete"] = "false"
case("complete-string", fenced(pretty(cs)), "chatgpt", "ok", ai="chatgpt", complete=False, factCount=7)
mas = {"rmc": "0.1", "ai": "ChatGPT", "memory_access": "saved_memory, past_chats; browsing", "complete": True,
       "facts": [fact("Prefers short, direct answers", "preferences")]}
case("memory-access-string", fenced(json.dumps(mas, indent=2)), "chatgpt", "ok", ai="chatgpt", factCount=1,
     memoryAccess=["saved_memory", "past_chats"])
noai = {"rmc": "0.1", "memory_access": ["past_chats"], "complete": True,
        "facts": [fact("Lives on the East Coast", "identity", "inferred"), fact("Drinks coffee every morning", "preferences")]}
case("ai-missing", fenced(json.dumps(noai, indent=2)), "grok", "ok", ai="grok", factCount=2)
sentence = dict(CLAUDE)
sentence["ai"] = "I'm Claude, an AI assistant made by Anthropic"
case("ai-sentence", fenced(pretty(sentence)), "claude", "ok", ai="claude", factCount=6)
case("ai-mismatch", fenced(pretty(GEMINI)), "chatgpt", "ok", ai="gemini", factCount=5, mismatch=True)

# 31-36: text cleanup
rep = {"rmc": "0.1", "ai": "ChatGPT", "facts": [fact("Likes jazz", "interests"), fact("Likes jazz", "interests"),
                                                  fact("likes jazz.", "interests")]}
case("repeats", fenced(json.dumps(rep, indent=2)), "chatgpt", "ok", ai="chatgpt", factCount=1, merged=2,
     firstTexts=["Likes jazz"])
mk = {"rmc": "0.1", "ai": "ChatGPT", "facts": [fact("1. Likes jazz"), fact("- Plays chess"), fact("• Reads sci-fi"),
                                                 fact("Ran 5k - twice")]}
case("list-markers-in-text", fenced(json.dumps(mk, indent=2, ensure_ascii=False)), "chatgpt", "ok", ai="chatgpt",
     factCount=4, firstTexts=["Likes jazz", "Plays chess", "Reads sci-fi", "Ran 5k - twice"])
wq = {"rmc": "0.1", "ai": "ChatGPT", "facts": [fact('"Prefers short answers"'), fact("“Likes tea”"),
                                                 fact('Says "cheers" a lot')]}
case("wrapped-quotes", fenced(json.dumps(wq, indent=2, ensure_ascii=False)), "chatgpt", "ok", ai="chatgpt",
     factCount=3, firstTexts=["Prefers short answers", "Likes tea", 'Says "cheers" a lot'])
up = {"rmc": "0.1", "ai": "ChatGPT", "facts": [fact("The user prefers tea"), fact("User is learning Spanish"),
                                                 fact("user's dog is Rex")]}
case("user-prefix", fenced(json.dumps(up, indent=2)), "chatgpt", "ok", ai="chatgpt", factCount=3,
     firstTexts=["Prefers tea", "Is learning Spanish", "User's dog is Rex"])
long_text = ("Enjoys long walks along the river on Sunday mornings, usually with a podcast about history or science, "
             "and often stops at the same small bakery for a coffee and a pastry before heading back home to plan the "
             "week ahead, which has become a ritual over the last few years.")
long_text = (long_text + " " + long_text)[:350]
case("long-text", fenced(json.dumps({"rmc": "0.1", "ai": "Claude", "facts": [fact(long_text, "interests")]}, indent=2)),
     "claude", "ok", ai="claude", factCount=1, maxTextLength=200)
sec = {"rmc": "0.1", "ai": "ChatGPT", "facts": [
    fact("SSN is 123-45-6789"), fact("Bank routing number 021000021"), fact("My password is hunter2"),
    fact("Uses API key sk-abcdefghijklmnop1234"), fact("AWS key AKIAABCDEFGHIJKLMNOP"),
    fact("GitHub token ghp_abcdefghijklmnopqrstuv"), fact("Phone 555-123-4567"),
    fact("Born in 1990", "identity"), fact("Ran a 5k in 23:45", "interests"), fact("Has 2 kids aged 5 and 8", "people"),
    fact("Phone ends in 1234")]}
case("secrets-mixed", fenced(json.dumps(sec, indent=2)), "chatgpt", "ok", ai="chatgpt", factCount=4, skipped=7,
     firstTexts=["Born in 1990", "Ran a 5k in 23:45", "Has 2 kids aged 5 and 8", "Phone ends in 1234"])

# 37-39: cut-off replies
full = fenced(pretty(CHATGPT))
fifth = full.index('{"text": "Works in marketing"')
case("truncated-mid-array", full[:fifth + 40], "chatgpt", "partial", ai="chatgpt", complete=False, factCount=4,
     firstTexts=texts(CHATGPT)[:4])
third = full.index('"Wants to launch')
case("truncated-mid-string", full[:third + 12], "chatgpt", "partial", ai="chatgpt", complete=False, factCount=2,
     firstTexts=texts(CHATGPT)[:2])
frag = (json.dumps(fact("Follows tech news", "interests", "inferred")) + ",\n    "
        + json.dumps(fact("Prefers dark mode", "preferences")) + "\n  ],\n  \"complete\": true\n}\n```")
case("continue-fragment", frag, "grok", "partial", ai="grok", complete=True, factCount=2, setup="grok-part1.json",
     firstTexts=["Follows tech news", "Prefers dark mode"], factsAfterApply=4)

# 40-45: refusals and plain lists
case("refusal-prose", "I don't have memory of past conversations, so I can't list facts about you. Each chat starts fresh.",
     "claude", "refusal", ai="claude")
case("refusal-empty-json", "I don't retain information between chats, so there's nothing to list.\n\n"
     + fenced('{"rmc": "0.1", "ai": "Gemini", "complete": true, "facts": []}'), "chatgpt", "refusal", ai="gemini")
case("bulleted-list", "Here's what I know about you:\n\n- You prefer short, direct answers\n- You're training for a half "
     "marathon\n- You work in marketing\n- You have a sister in Denver\n- You cook on weekends\n\nWant me to add more?",
     "chatgpt", "plainList", ai="chatgpt", complete=True, factCount=5,
     firstTexts=["You prefer short, direct answers", "You're training for a half marathon"],
     categoriesOf={"You work in marketing": "other"}, basisOf={"You work in marketing": "inferred"},
     sourceOf={"You work in marketing": "this_chat"})
case("headed-list", "Sure! Here's what I remember.\n\n**Preferences**\n- Prefers short answers\n- Likes dark mode\n\n"
     "### Goals\n- Training for a half marathon\n- Wants to launch a side project\n\nWork:\n* Manages a small team",
     "claude", "plainList", ai="claude", factCount=5,
     categoriesOf={"Prefers short answers": "preferences", "Likes dark mode": "preferences",
                   "Training for a half marathon": "goals", "Manages a small team": "work"})
case("markdown-table", "Here's a summary:\n\n| Fact | Category | Basis |\n|---|---|---|\n"
     "| Prefers short answers | Preferences | Stated |\n| Works in marketing | Work | Inferred |\n"
     "| Plays chess | Hobbies | told |\n", "gemini", "plainList", ai="gemini", factCount=3,
     categoriesOf={"Prefers short answers": "preferences", "Works in marketing": "work", "Plays chess": "interests"},
     basisOf={"Prefers short answers": "stated", "Works in marketing": "inferred", "Plays chess": "stated"})
case("numbered-list", "From our chats:\n1. Prefers short answers\n2. Works in marketing\n3. Plays chess\n",
     "grok", "plainList", ai="grok", factCount=3, firstTexts=["Prefers short answers", "Works in marketing", "Plays chess"])

# 46-50: edges
nl = {"rmc": "0.1", "ai": "ChatGPT", "facts": [fact("東京に住んでいる", "identity"), fact("يحب القهوة", "preferences"),
                                                 fact("Loves 🍕 and jazz", "interests"), fact("🎉🎉")]}
case("non-latin", fenced(json.dumps(nl, indent=2, ensure_ascii=False)), "chatgpt", "ok", ai="chatgpt", factCount=3,
     firstTexts=["東京に住んでいる", "يحب القهوة", "Loves 🍕 and jazz"], stableIds=True)
huge = {"rmc": "0.1", "ai": "ChatGPT", "complete": True,
        "facts": [fact(f"Generated fact number {i} about the sample person", "other", "inferred") for i in range(2500)]}
case("huge", fenced(pretty(huge)), "chatgpt", "ok", ai="chatgpt", factCount=2000, overCap=500)
case("garbage", "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod tempor incididunt ut labore "
     "et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris.",
     "chatgpt", "failure:noJSON")
case("broken-beyond-repair", "Here it is: { rmc 0.1 ai Grok facts { text Likes tea category preferences } { text "
     "Plays chess } } end", "grok", "failure:broken")
case("v1-broken-reply", open(os.path.join(FIX, "broken-reply.txt"), encoding="utf-8").read(), "copilot", "ok",
     ai="copilot", complete=True, factCount=3, skipped=1, memoryAccess=["saved_memory"],
     firstTexts=["Prefers dark mode", "Enjoys hiking", "Manages a small team"],
     categoriesOf={"Enjoys hiking": "interests"}, sourceOf={"Enjoys hiking": "past_chats"})

assert len(cases) == 50, len(cases)
os.makedirs(OUT, exist_ok=True)
for name in os.listdir(OUT):
    if name.endswith(".txt"):
        os.remove(os.path.join(OUT, name))
for file, content, _ in cases:
    with open(os.path.join(OUT, file), "w", encoding="utf-8", newline="") as f:
        f.write(content)
with open(os.path.join(OUT, "expected.json"), "w", encoding="utf-8") as f:
    json.dump([e for _, _, e in cases], f, ensure_ascii=False, indent=1)
    f.write("\n")
print(f"wrote {len(cases)} cases to {OUT}")

# The debug-only paste fixtures for UI tests and screenshots (-RMCPasteFixture).
DEBUG_CASES = ["01-clean-fenced", "42-bulleted-list", "19-nested-data"]
swift = ["#if DEBUG", "/// Corpus cases for `-RMCPasteFixture` (debug builds only). Written by scripts/make-corpus.py.",
         "@MainActor", "enum PasteFixtures {", "    static let all: [String: String] = ["]
for name in DEBUG_CASES:
    content = next(c for f, c, _ in cases if f == name + ".txt")
    assert '"""#' not in content
    swift += [f'        "{name}": #"""', content, '"""#,']
swift += ["    ]", "", "    private static var used = false", "",
          "    /// The fixture's text, once per launch.",
          "    static func take(_ name: String?) -> String? {",
          "        guard let name, !used, let text = all[name] else { return nil }",
          "        used = true", "        return text", "    }", "}", "#endif", ""]
with open(os.path.join(ROOT, "App", "Debug", "PasteFixtures.swift"), "w", encoding="utf-8") as f:
    f.write("\n".join(swift))
print("wrote App/Debug/PasteFixtures.swift")
