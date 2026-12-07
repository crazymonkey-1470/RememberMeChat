import XCTest
@testable import RMCCore

/// Overnight audit, Phase 5: deadlines around daylight saving changes and in other time zones,
/// and date text that doesn't depend on the phone's region or calendar settings.
final class DeadlineTimeZoneTests: XCTestCase {
    let reg = JurisdictionRegistry.shared
    let newYork = TimeZone(identifier: "America/New_York")!
    let london = TimeZone(identifier: "Europe/London")!
    let auckland = TimeZone(identifier: "Pacific/Auckland")!

    /// A wall-clock time in a zone.
    func at(_ ymdhm: String, _ zone: TimeZone) -> Date {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: ymdhm)!
    }

    func testDaysDeadlineAcrossSpringForward() {
        // US clocks spring forward on Mar 8, 2026. 45 days from 11:30 pm Feb 20 is still Apr 6, not Apr 7.
        let sent = at("2026-02-20 23:30", newYork)
        let due = Deadlines.due(sentAt: sent, jurisdiction: reg.resolve(id: "us-nj"), timeZone: newYork)
        XCTAssertEqual(DateText.ymd(due, timeZone: newYork), "2026-04-06")
        XCTAssertEqual(DateText.days(from: sent, to: due, timeZone: newYork), 45)
    }

    func testDaysDeadlineAcrossFallBack() {
        // US clocks fall back on Nov 1, 2026: a day 25 hours long mustn't count twice.
        let sent = at("2026-10-15 00:30", newYork)
        let due = Deadlines.due(sentAt: sent, jurisdiction: reg.resolve(id: "us-nj"), timeZone: newYork)
        XCTAssertEqual(DateText.ymd(due, timeZone: newYork), "2026-11-29")
        XCTAssertEqual(DateText.days(from: sent, to: due, timeZone: newYork), 45)
    }

    func testMonthDeadlineAcrossUKClockChange() {
        // UK clocks go forward on Mar 29, 2026. One month from 11 pm Mar 15 is Apr 15.
        let sent = at("2026-03-15 23:00", london)
        let due = Deadlines.due(sentAt: sent, jurisdiction: reg.resolve(id: "uk"), timeZone: london)
        XCTAssertEqual(DateText.ymd(due, timeZone: london), "2026-04-15")
    }

    func testOverdueTurnsOnTheDayAfterTheDueDateInTheLocalZone() {
        var r = PrivacyRequest(id: "r", aiKey: "chatgpt", kinds: [.delete], jurisdictionId: "us-nj", subject: "s", body: "b", channel: .manual, createdAt: at("2026-02-20 09:00", newYork))
        r.sentAt = at("2026-02-20 09:00", newYork)
        r.dueAt = Deadlines.due(sentAt: r.sentAt!, jurisdiction: reg.resolve(id: "us-nj"), timeZone: newYork)
        XCTAssertFalse(RequestStatus.of(r, now: at("2026-04-06 23:59", newYork), timeZone: newYork).isOverdue)
        XCTAssertEqual(RequestStatus.of(r, now: at("2026-04-07 00:01", newYork), timeZone: newYork), .overdue(days: 1, due: r.dueAt!))
    }

    func testTravellingDoesntCrashOrGoNegative() {
        // Sent in New York, read in Auckland (18 hours ahead in December): the status still reads sensibly.
        // The due moment (8 pm Jan 19 in New York) is already Jan 20 in Auckland, and dates show in the
        // phone's current zone, so the date moves a day. That's the same moment, not a later deadline.
        var r = PrivacyRequest(id: "r", aiKey: "chatgpt", kinds: [.access], jurisdictionId: "us-nj", subject: "s", body: "b", channel: .manual, createdAt: at("2026-12-05 20:00", newYork))
        r.sentAt = r.createdAt
        r.dueAt = Deadlines.due(sentAt: r.createdAt, jurisdiction: reg.resolve(id: "us-nj"), timeZone: newYork)
        let status = RequestStatus.of(r, now: at("2026-12-06 14:00", auckland), timeZone: auckland)
        XCTAssertFalse(status.isOverdue)
        XCTAssertEqual(status.text(timeZone: auckland), "Due Jan 20, 2027")
        XCTAssertEqual(status.text(timeZone: newYork), "Due Jan 19, 2027")
    }

    func testDateTextIgnoresRegionAndCalendarSettings() {
        // DateText builds its own Gregorian calendar and English month names, so a phone set to
        // Thai (Buddhist calendar), Japanese (imperial calendar) or German shows the same text.
        let d = at("2027-01-19 12:00", newYork)
        XCTAssertEqual(DateText.short(d, timeZone: newYork), "Jan 19, 2027")
        XCTAssertEqual(DateText.long(d, timeZone: newYork), "January 19, 2027")
        XCTAssertEqual(DateText.ymd(d, timeZone: newYork), "2027-01-19")
        XCTAssertEqual(DateText.calendar(newYork).identifier, .gregorian)
    }
}
