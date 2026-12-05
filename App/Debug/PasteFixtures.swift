#if DEBUG
/// Corpus cases for `-RMCPasteFixture` (debug builds only). Written by scripts/make-corpus.py.
@MainActor
enum PasteFixtures {
    static let all: [String: String] = [
        "01-clean-fenced": #"""
Here's everything I know about you, in the format you asked for.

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
"""#,
        "42-bulleted-list": #"""
Here's what I know about you:

- You prefer short, direct answers
- You're training for a half marathon
- You work in marketing
- You have a sister in Denver
- You cook on weekends

Want me to add more?
"""#,
        "19-nested-data": #"""
{
  "data": {
    "rmc": "0.1",
    "ai": "Claude",
    "memory_access": [
      "saved_memory",
      "past_chats"
    ],
    "complete": true,
    "facts": [
      {
        "text": "Prefers short, direct answers.",
        "category": "preferences",
        "scope": "personal",
        "basis": "stated",
        "source": "saved_memory"
      },
      {
        "text": "Likes examples over theory",
        "category": "preferences",
        "scope": "personal",
        "basis": "stated",
        "source": "past_chats"
      },
      {
        "text": "Training for a half marathon",
        "category": "goals",
        "scope": "personal",
        "basis": "stated",
        "source": "past_chats"
      },
      {
        "text": "Learning Spanish",
        "category": "skills",
        "scope": "personal",
        "basis": "stated",
        "source": "past_chats"
      },
      {
        "text": "Manages a small team",
        "category": "work",
        "scope": "work",
        "basis": "stated",
        "source": "past_chats"
      },
      {
        "text": "Follows AI news",
        "category": "interests",
        "scope": "personal",
        "basis": "inferred",
        "source": "past_chats"
      }
    ]
  }
}
"""#,
    ]

    private static var used = false

    /// The fixture's text, once per launch.
    static func take(_ name: String?) -> String? {
        guard let name, !used, let text = all[name] else { return nil }
        used = true
        return text
    }
}
#endif
