# Questions for the lawyer (overnight audit, Phase 10)

Things in `Packages/RMCCore/Sources/RMCCore/Resources/data/jurisdictions.json` that I couldn't confirm from an official source tonight. Nothing here was changed: the app never makes up legal facts, so these wait for someone qualified. Each line says what the app says now and what to check.

1. **States counted as "in effect" (us-state).** The app lists 18 states, plus New Jersey and California on their own, as having a privacy law in effect, and Alabama, Louisiana, Oklahoma and Vermont as passed but not in effect yet. Its only source is a MultiState article (Oct 28, 2026). Check the list and each law's effective date against the state statutes.
2. **Iowa's deadline.** The app uses 45 days (plus 45) for every state in us-state, and labels it "usually 45 days; check your state's law". My understanding is that Iowa allows 90 days. If so, the app would call an Iowa request overdue too early. Decide whether Iowa (and any other state that differs) needs its own entry.
3. **Appeals in us-state.** The app says appeals are "typically" available, with a 60-day answer. My understanding is that Utah's law has no appeal right. Check each state, and whether the appeal letter should be hidden for states without one.
4. **New Jersey appeal deadline.** The app says a company must answer an appeal within 45 days. Check against N.J.S.A. 56:8-166.4 et seq. and the Division of Consumer Affairs FAQ.
5. **New Jersey: no private right of action.** The app says "You can't sue a company under this law yourself." Confirm.
6. **UK complaints.** The app sends people to the ICO after one month with no answer. The Data (Use and Access) Act 2025 adds a step where people complain to the company first, and companies must handle those complaints. Check whether that part is in force and whether the app's wording should change.
7. **CCPA appeals.** The app says there's no appeal under the CCPA, and points people to the California Privacy Protection Agency. Confirm.
8. **GDPR and UK GDPR extension.** The app uses one month plus up to two more for complex requests (Art. 12(3)). Confirm the wording "if the company tells you" is right (the company must say so within the first month, with reasons).
9. **Request letters.** As before (LAUNCH-CHECKLIST step 11): the access, deletion, training opt-out, appeal and complaint texts in `Requests.swift`.

Also seen, but not legal: a request's due date shows in the phone's current time zone, so someone who sends a request in New York and then travels to New Zealand sees the due date a day later. It's the same moment, and `DeadlineTimeZoneTests.testTravellingDoesntCrashOrGoNegative` pins it down.
