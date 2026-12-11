import XCTest
@testable import RMCCore

final class DeadlineTests: XCTestCase {
    let reg = JurisdictionRegistry.shared

    func testVectors() {
        let sent = date("2026-12-05")
        let nj = reg.resolve(id: "us-nj")
        let njDue = Deadlines.due(sentAt: sent, jurisdiction: nj, timeZone: utc)
        XCTAssertEqual(DateText.ymd(njDue, timeZone: utc), "2027-01-19")
        XCTAssertEqual(DateText.ymd(Deadlines.extended(due: njDue, jurisdiction: nj, timeZone: utc), timeZone: utc), "2027-03-05")
        let eu = reg.resolve(id: "eu")
        let euDue = Deadlines.due(sentAt: sent, jurisdiction: eu, timeZone: utc)
        XCTAssertEqual(DateText.ymd(euDue, timeZone: utc), "2027-01-05")
        XCTAssertEqual(DateText.ymd(Deadlines.extended(due: euDue, jurisdiction: eu, timeZone: utc), timeZone: utc), "2027-03-05")
        XCTAssertEqual(DateText.ymd(Deadlines.due(sentAt: date("2027-01-31"), jurisdiction: eu, timeZone: utc), timeZone: utc), "2027-02-28")
        XCTAssertEqual(DateText.ymd(Deadlines.due(sentAt: sent, jurisdiction: reg.resolve(id: "us-none"), timeZone: utc), timeZone: utc), "2027-01-04")
        XCTAssertEqual(DateText.ymd(Deadlines.due(sentAt: sent, jurisdiction: reg.resolve(id: "us-ca"), timeZone: utc), timeZone: utc), "2027-01-19")
        XCTAssertEqual(DateText.ymd(Deadlines.due(sentAt: sent, jurisdiction: reg.resolve(id: "uk"), timeZone: utc), timeZone: utc), "2027-01-05")
    }

    func testStateNotYetInEffect() {
        let r = reg.resolve(id: "us-state", state: "Vermont")
        XCTAssertEqual(r.id, "us-none")
        XCTAssertEqual(r.note, "Vermont's law isn't in effect yet.")
        XCTAssertFalse(r.hasLaw)
        let t = reg.resolve(id: "us-state", state: "Texas")
        XCTAssertEqual(t.lawShort, "Texas privacy law")
        XCTAssertEqual(t.citeLine, "Under Texas's consumer data privacy law")
        XCTAssertTrue(t.appealAvailable)
        XCTAssertEqual(t.appealDays, 60)
    }
}

final class LetterTests: XCTestCase {
    let reg = JurisdictionRegistry.shared

    func letter(_ id: String, kinds: Set<RequestKind>, facts: [String] = [], state: String? = nil, country: String? = nil,
                ai: String = "chatgpt", vault: Vault = sampleVault()) -> RequestLetter {
        let keys = facts.compactMap { vault.fact(text: $0)?.key }
        return RequestText.letter(vault: vault, aiKey: ai, kinds: kinds, jurisdiction: reg.resolve(id: id, state: state, country: country),
                                  name: "Sam Rivera", email: "sam@example.com", factKeys: keys, timeZone: utc)
    }

    func testNewJerseyLetter() {
        let l = letter("us-nj", kinds: [.access, .delete])
        XCTAssertEqual(l.subject, "Request to access and delete my personal data – New Jersey Data Privacy Act")
        let expected = """
        Hello OpenAI privacy team,

        I'm a ChatGPT user (account email: sam@example.com) and a resident of New Jersey. Under the New Jersey Data Privacy Act, I'm making the following requests about my personal data.

        1. Access: please send me a copy of the personal data you hold about me, including my conversations, saved memories and any profile or inferences about me, along with where it came from, who you've shared it with, and how long you'll keep it.
        2. Deletion: please delete the personal data you hold about me, including my conversations and saved memories.
        3. Please confirm what you did, and tell me about anything you couldn't do and why.

        I'm sending this from the email address on my account. Let me know if you need anything else to confirm it's me.

        The New Jersey Data Privacy Act gives you 45 days to respond.

        Thank you,
        Sam Rivera
        """
        XCTAssertEqual(l.body, expected)
    }

    func testWithFactsAndAllKinds() {
        let l = letter("us-ca", kinds: [.access, .delete, .suppress, .noTraining], facts: ["Works in marketing", "Has a sister in Denver"])
        // With facts chosen, the deletion is of those facts only, never the whole account (Codex audit, Dec 11).
        XCTAssertTrue(l.body.contains("2. Deletion: please delete these items ChatGPT told me it knows about me on December 5, 2026, from my saved memories and from any profile or inferences you hold about me:\n   • Works in marketing\n   • Has a sister in Denver\nThis request is only about these items. Please don't delete my account, my other conversations or my other memories.\n3. Please stop ChatGPT from stating these items about me in its responses.\n4. Please stop using my personal data and conversations to train or improve your models.\n5. Please confirm what you did"))
        XCTAssertFalse(l.body.contains("including my conversations and saved memories."))
        XCTAssertTrue(l.body.contains("The CCPA gives you 45 days to respond."))
        XCTAssertTrue(l.body.contains("a resident of California. Under the California Consumer Privacy Act (CCPA), I'm"))
        XCTAssertEqual(l.subject, "Request to access my personal data and delete certain facts – CCPA")
    }

    /// One fact to forget makes a letter about that fact, not one that deletes everything (Codex audit, Dec 11).
    func testDeletingOneFactAsksOnlyForThatFact() {
        let one = letter("eu", kinds: [.delete, .suppress], facts: ["Works in marketing"])
        XCTAssertEqual(one.subject, "Request to delete certain facts about me – GDPR")
        XCTAssertTrue(one.body.contains("1. Deletion: please delete these items ChatGPT told me it knows about me on December 5, 2026, from my saved memories and from any profile or inferences you hold about me (Article 17):\n   • Works in marketing\nThis request is only about these items."))
        XCTAssertFalse(one.body.contains("including my conversations"))
        // With no fact chosen, "Delete" still means all of it.
        let all = letter("eu", kinds: [.delete])
        XCTAssertTrue(all.body.contains("1. Deletion: please delete the personal data you hold about me, including my conversations and saved memories (Article 17)."))
        XCTAssertEqual(all.subject, "Request to delete my personal data – GDPR")
        XCTAssertEqual(RequestText.kindsText([.access, .delete], specificFacts: true), "send me a copy of my personal data and delete certain facts about me")
    }

    func testOnlyThisAIsFacts() {
        // "Learning Spanish" is Claude's only; it must not appear in a letter to OpenAI.
        let l = letter("us-nj", kinds: [.delete], facts: ["Learning Spanish", "Works in marketing"])
        XCTAssertFalse(l.body.contains("Learning Spanish"))
        XCTAssertTrue(l.body.contains("• Works in marketing"))
        let claude = letter("us-nj", kinds: [.delete], facts: ["Learning Spanish", "Works in marketing"], ai: "claude")
        XCTAssertTrue(claude.body.contains("• Learning Spanish"))
        XCTAssertFalse(claude.body.contains("Works in marketing"))
        XCTAssertTrue(claude.body.hasPrefix("Hello Anthropic privacy team,"))
    }

    func testSuppressNeedsFacts() {
        let l = letter("us-nj", kinds: [.suppress, .noTraining])
        XCTAssertFalse(l.body.contains("stating these items"))
        XCTAssertEqual(l.subject, "Request about how you use my personal data – New Jersey Data Privacy Act")
        let s = letter("us-nj", kinds: [.suppress], facts: ["Works in marketing"])
        XCTAssertTrue(s.body.contains("1. Please stop ChatGPT from stating these items about me in its responses.\n   • Works in marketing\n2. Please confirm"))
    }

    func testSubjects() {
        let nj = reg.resolve(id: "us-nj")
        XCTAssertEqual(RequestText.subject(kinds: [.access], jurisdiction: nj), "Request for a copy of my personal data – New Jersey Data Privacy Act")
        XCTAssertEqual(RequestText.subject(kinds: [.delete, .noTraining], jurisdiction: reg.resolve(id: "eu")), "Request to delete my personal data – GDPR")
        XCTAssertEqual(RequestText.subject(kinds: [.noTraining], jurisdiction: reg.resolve(id: "uk")), "Request about how you use my personal data – UK GDPR")
        XCTAssertEqual(RequestText.subject(kinds: [.access, .delete], jurisdiction: reg.resolve(id: "other")), "Request to access and delete my personal data")
        XCTAssertEqual(RequestText.subject(kinds: [.access], jurisdiction: reg.resolve(id: "us-state", state: "Oregon")), "Request for a copy of my personal data – Oregon privacy law")
    }

    func testEveryJurisdiction() {
        for j in reg.jurisdictions {
            let l = letter(j.id, kinds: [.access, .delete, .noTraining], facts: ["Works in marketing"], state: "Oregon", country: "Ireland")
            XCTAssertTrue(l.body.hasPrefix("Hello OpenAI privacy team,\n\n"), j.id)
            XCTAssertTrue(l.body.hasSuffix("Thank you,\nSam Rivera"), j.id)
            XCTAssertTrue(l.body.contains("• Works in marketing"), j.id)
            XCTAssertFalse(l.body.contains("{State}"), j.id)
            let plain = letter(j.id, kinds: [.access], state: "Oregon")
            XCTAssertFalse(plain.body.contains("•"), j.id)
        }
        XCTAssertTrue(letter("us-state", kinds: [.access], state: "Oregon").body.contains("a resident of Oregon. Under Oregon's consumer data privacy law, I'm"))
        XCTAssertTrue(letter("us-state", kinds: [.access], state: "Oregon").body.contains("Please respond within the time Oregon's law requires."))
        XCTAssertTrue(letter("us-none", kinds: [.access]).body.contains("I'm a ChatGPT user (account email: sam@example.com). I'm making the following"))
        XCTAssertTrue(letter("us-none", kinds: [.access]).body.contains("Please reply within 30 days."))
        XCTAssertTrue(letter("other", kinds: [.access]).body.contains("Please reply within 30 days."))
        XCTAssertTrue(letter("eu", kinds: [.access], country: "Ireland").body.contains("a resident of Ireland. Under the GDPR, I'm"))
        XCTAssertTrue(letter("eu", kinds: [.access]).body.contains("a resident of the EU."))
        XCTAssertTrue(letter("uk", kinds: [.access]).body.contains("a resident of the UK. Under the UK GDPR, I'm"))
        XCTAssertTrue(letter("eu", kinds: [.access]).body.contains("The GDPR gives you one month to respond."))
        XCTAssertTrue(letter("uk", kinds: [.access]).body.contains("The UK GDPR gives you one month to respond."))
        XCTAssertTrue(letter("us-state", kinds: [.access], state: "Vermont").body.contains("Please reply within 30 days."))
    }

    func testArticlesForGDPR() {
        for id in ["eu", "uk"] {
            let l = letter(id, kinds: [.access, .delete, .noTraining])
            XCTAssertTrue(l.body.contains("how long you'll keep it (Article 15)."), id)
            XCTAssertTrue(l.body.contains("saved memories (Article 17)."), id)
            XCTAssertTrue(l.body.contains("train or improve your models. I object to this use under Article 21."), id)
        }
        let nj = letter("us-nj", kinds: [.access, .delete, .noTraining])
        XCTAssertFalse(nj.body.contains("Article"))
    }

    func testPlaceholdersWhenDetailsMissing() {
        let l = RequestText.letter(vault: sampleVault(), aiKey: "chatgpt", kinds: [.access], jurisdiction: reg.resolve(id: nil),
                                   name: " ", email: "", factKeys: [], timeZone: utc)
        XCTAssertTrue(l.body.contains("(account email: [your account email])"))
        XCTAssertTrue(l.body.hasSuffix("Thank you,\n[Your name]"))
    }

    func testChannels() {
        XCTAssertEqual(RequestText.channel(for: "chatgpt"), .email("dsar@openai.com"))
        XCTAssertEqual(RequestText.channel(for: "claude"), .email("privacy@anthropic.com"))
        XCTAssertEqual(RequestText.channel(for: "gemini"), .form("https://support.google.com/policies/contact/general_privacy_form"))
        XCTAssertEqual(RequestText.channel(for: "grok"), .form("https://spacexsi.com/privacy-portal"))
        XCTAssertEqual(RequestText.channel(for: "other:le-chat"), .manual)
    }

    func testMailtoEncoding() {
        let url = RequestText.mailto(to: "dsar@openai.com", subject: "Request – A & B", body: "Line one\n   • Fact & more\nDone?")
        XCTAssertEqual(url, "mailto:dsar@openai.com?subject=Request%20%E2%80%93%20A%20%26%20B&body=Line%20one%0D%0A%20%20%20%E2%80%A2%20Fact%20%26%20more%0D%0ADone%3F")
    }
}

final class AppealComplaintTests: XCTestCase {
    let reg = JurisdictionRegistry.shared

    func request(sent: Date = date("2026-12-05"), events: [RequestEvent] = [], jurisdiction: String = "us-nj") -> PrivacyRequest {
        let j = reg.resolve(id: jurisdiction)
        return PrivacyRequest(id: "r1", aiKey: "chatgpt", kinds: [.access, .delete], jurisdictionId: jurisdiction,
                              subject: "Subject", body: "Original body", channel: .email("dsar@openai.com"), createdAt: sent,
                              sentAt: sent, dueAt: Deadlines.due(sentAt: sent, jurisdiction: j, timeZone: utc),
                              events: [RequestEvent(at: sent, kind: .sent)] + events)
    }

    func testAppealRefused() {
        let r = request(events: [RequestEvent(at: date("2026-12-20"), kind: .refused)])
        let appeal = RequestText.appeal(request: r, vault: sampleVault(), jurisdiction: reg.resolve(id: "us-nj"), name: "Sam Rivera",
                                        now: date("2026-12-21"), timeZone: utc)
        XCTAssertEqual(appeal?.subject, "Appeal of your decision on my privacy request")
        let expected = """
        Hello OpenAI privacy team,

        On December 5, 2026 I asked you to send me a copy of my personal data and delete my personal data. On December 20, 2026 you declined it.

        Under the New Jersey Data Privacy Act, I'm appealing that decision. Please review it and tell me the result within 45 days.

        My original request is below.

        Thank you,
        Sam Rivera

        ---
        Original body
        """
        XCTAssertEqual(appeal?.body, expected)
    }

    func testAppealPartlyAndOverdue() {
        let partly = RequestText.appeal(request: request(events: [RequestEvent(at: date("2026-12-20"), kind: .partlyCompleted)]),
                                        vault: sampleVault(), jurisdiction: reg.resolve(id: "us-nj"), name: "Sam", now: date("2026-12-21"), timeZone: utc)
        XCTAssertTrue(partly!.body.contains("On December 20, 2026 you completed only part of it."))
        let overdue = RequestText.appeal(request: request(), vault: sampleVault(), jurisdiction: reg.resolve(id: "us-nj"), name: "Sam",
                                         now: date("2027-01-25"), timeZone: utc)
        XCTAssertTrue(overdue!.body.contains("I haven't had a response, and the deadline was January 19, 2027."))
        // Not overdue yet and no outcome: nothing to appeal.
        XCTAssertNil(RequestText.appeal(request: request(), vault: sampleVault(), jurisdiction: reg.resolve(id: "us-nj"), name: "Sam",
                                        now: date("2027-01-10"), timeZone: utc))
    }

    func testAppealAvailability() {
        let refused = request(events: [RequestEvent(at: date("2026-12-20"), kind: .refused)])
        for (id, available) in [("us-nj", true), ("us-ca", false), ("eu", false), ("uk", false), ("us-none", false), ("other", false)] {
            let a = RequestText.appeal(request: refused, vault: sampleVault(), jurisdiction: reg.resolve(id: id), name: "Sam", now: date("2026-12-21"), timeZone: utc)
            XCTAssertEqual(a != nil, available, id)
        }
        XCTAssertNotNil(RequestText.appeal(request: refused, vault: sampleVault(), jurisdiction: reg.resolve(id: "us-state", state: "Texas"),
                                           name: "Sam", now: date("2026-12-21"), timeZone: utc))
    }

    func testComplaintSummary() {
        let r = request(events: [RequestEvent(at: date("2027-01-25"), kind: .noResponse)])
        let s = RequestText.complaintSummary(request: r, vault: sampleVault(), jurisdiction: reg.resolve(id: "us-nj"), timeZone: utc)
        let expected = """
        Company: OpenAI (ChatGPT)
        My request: send me a copy of my personal data and delete my personal data. Sent 2026-12-05 by email to dsar@openai.com.
        Law: New Jersey Data Privacy Act. Response was due 2027-01-19.
        What happened:
        2026-12-05: Sent
        2027-01-25: No response
        What I want: the company to complete my request.
        """
        XCTAssertEqual(s, expected)
        var form = r
        form.channel = .form("https://spacexsi.com/privacy-portal")
        XCTAssertTrue(RequestText.complaintSummary(request: form, vault: sampleVault(), jurisdiction: reg.resolve(id: "other"), timeZone: utc)
            .contains("by the company's form.\nLaw: No specific law."))
    }

    func testKindsText() {
        XCTAssertEqual(RequestText.kindsText([.access]), "send me a copy of my personal data")
        XCTAssertEqual(RequestText.kindsText([.suppress, .access, .delete, .noTraining]),
                       "send me a copy of my personal data, delete my personal data, stop using my data to train your models and stop stating certain facts about me")
        XCTAssertEqual(RequestText.kindsLabel([.delete, .access]), "Access · Delete")
    }

    func testStatus() {
        let r = request()
        XCTAssertEqual(RequestStatus.of(r, now: date("2026-12-10"), timeZone: utc).text(timeZone: utc), "Due Jan 19, 2027")
        XCTAssertEqual(RequestStatus.of(r, now: date("2027-01-19"), timeZone: utc).text(timeZone: utc), "Due Jan 19, 2027")
        XCTAssertEqual(RequestStatus.of(r, now: date("2027-01-22"), timeZone: utc).text(timeZone: utc), "Overdue by 3 days")
        let done = request(events: [RequestEvent(at: date("2026-12-26"), kind: .completed)])
        XCTAssertEqual(RequestStatus.of(done, now: date("2027-02-01"), timeZone: utc).text(timeZone: utc), "Done")
        var draft = request(); draft.sentAt = nil
        XCTAssertEqual(RequestStatus.of(draft, now: date("2027-02-01"), timeZone: utc), .draft)
        // Overdue nudge.
        var v = sampleVault()
        v.privacyRequests = [r]
        XCTAssertEqual(Nudges.current(vault: v, now: date("2027-01-22"), isSample: true, timeZone: utc).map(\.text),
                       ["OpenAI hasn't answered your request. It was due Jan 19, 2027."])
    }

    func testReceipt() {
        let done = request(events: [RequestEvent(at: date("2026-12-26"), kind: .completed)])
        let receipt = RequestReceipt.make(request: done, vault: sampleVault(), now: date("2027-01-01"), timeZone: utc)
        XCTAssertEqual(receipt.headline, "I asked OpenAI to send me a copy of my personal data and delete my personal data on December 5, 2026")
        XCTAssertEqual(receipt.outcome, "Answered in 21 days")
        XCTAssertEqual(RequestReceipt.make(request: request(), vault: sampleVault(), now: date("2027-01-25"), timeZone: utc).outcome, "Not answered after 51 days")
    }
}

final class TransparencyTests: XCTestCase {
    func testCountsOnlyAndNoFactText() throws {
        var v = sampleVault()
        SamplePerson.applyGradingScenario(to: &v, now: day())
        let cat = v.fact(text: "Has a cat named Biscuit")!
        v.askToForget(aiKey: "gemini", factIds: [cat.id], now: day())
        try v.importReply(Fixture.text("gemini-after-forget.json"), pickedKey: "gemini", now: day(2))
        let j = JurisdictionRegistry.shared.resolve(id: "us-nj")
        let sent = date("2026-10-01")
        v.privacyRequests = [
            PrivacyRequest(id: "a", aiKey: "chatgpt", kinds: [.delete], jurisdictionId: "us-nj", factKeys: [cat.key], subject: "s", body: "Works in marketing",
                           channel: .email("dsar@openai.com"), createdAt: sent, sentAt: sent, dueAt: Deadlines.due(sentAt: sent, jurisdiction: j, timeZone: utc),
                           events: [RequestEvent(at: sent, kind: .sent), RequestEvent(at: date("2026-10-22"), kind: .completed)]),
            PrivacyRequest(id: "b", aiKey: "gemini", kinds: [.access], jurisdictionId: "us-nj", subject: "s", body: "b",
                           channel: .form("x"), createdAt: sent, sentAt: sent, dueAt: Deadlines.due(sentAt: sent, jurisdiction: j, timeZone: utc),
                           events: [RequestEvent(at: sent, kind: .sent)]),
        ]
        let r = TransparencyReportData.make(from: v, now: day(2), timeZone: utc)
        XCTAssertEqual(r.headline, "3 AIs checked · 10 facts · 2 wrong")
        XCTAssertEqual(r.forgetLine, "1 no longer reported · 0 still reported")
        XCTAssertEqual(r.requestsSent, 2)
        XCTAssertEqual(r.requestsAnswered, 1)
        XCTAssertEqual(r.requestsOverdue, 1)
        XCTAssertEqual(r.companyLines.map(\.line), ["OpenAI · answered in 21 days", "Google · not answered after 67 days"])
        let all = r.allText().joined(separator: "\n")
        for fact in v.facts.values { XCTAssertFalse(all.contains(fact.text), fact.text) }
        XCTAssertFalse(all.contains("Has a cat named Biscuit"))
        XCTAssertEqual(r.allText(excluding: ["a"]).filter { $0.contains("OpenAI") }.count, 0)
    }
}
