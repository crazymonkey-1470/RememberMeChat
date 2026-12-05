import Foundation
import XCTest
@testable import RMCCore

enum Fixture {
    static func text(_ name: String) -> String {
        let parts = name.split(separator: ".")
        let url = Bundle.module.url(forResource: String(parts[0]), withExtension: String(parts[1]), subdirectory: "Fixtures")
            ?? Bundle.module.url(forResource: String(parts[0]), withExtension: String(parts[1]))
        guard let url, let data = try? Data(contentsOf: url) else { fatalError("Missing fixture \(name)") }
        return String(decoding: data, as: UTF8.self)
    }
}

let utc = TimeZone(identifier: "UTC")!

/// 2026-12-05 12:00 UTC plus whole days.
func day(_ offset: Int = 0, hour: Int = 12) -> Date {
    var c = DateComponents()
    c.year = 2026; c.month = 12; c.day = 5; c.hour = hour
    return DateText.calendar(utc).date(from: c)!.addingTimeInterval(Double(offset) * 86_400)
}

func date(_ ymd: String) -> Date {
    let p = ymd.split(separator: "-").map { Int($0)! }
    var c = DateComponents()
    c.year = p[0]; c.month = p[1]; c.day = p[2]; c.hour = 12
    return DateText.calendar(utc).date(from: c)!
}

func sampleVault(now: Date = day()) -> Vault {
    var v = Vault(now: now)
    XCTAssertNoThrow(try v.importReply(Fixture.text("chatgpt.json"), pickedKey: "chatgpt", now: now))
    XCTAssertNoThrow(try v.importReply(Fixture.text("claude.json"), pickedKey: "claude", now: now))
    XCTAssertNoThrow(try v.importReply(Fixture.text("gemini.json"), pickedKey: "gemini", now: now))
    return v
}

extension Vault {
    func fact(text: String) -> Fact? { facts.values.first { $0.text == text } }
}
