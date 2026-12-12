# CI report

- commit: 76446fe6d4a73b399993e1f8d802db65679bd3c5
- branch: claude/ios-v1-x5yw7z
- xcode: Xcode 26.6 Build version 17F113 
- simulator: iPhone 17 Pro (iOS 26.5.0)
- time (UTC): 2026-12-12 07:00:34

## Steps
- privacy check: pass
- testflight preflight tests: pass
- site check: pass
- source check script tests: pass
- App Store build pick tests: pass
- core tests (swift test): pass
- xcodegen: pass
- pick simulator (iPhone 17 Pro (iOS 26.5.0)): pass
- xcodebuild test: FAIL
- screenshots: pass
- release build (device, unsigned): pass
- binary: no NSURLSession symbols: pass
- binary: no NWConnection symbols: pass
- binary: no nw_connection symbols: pass
- binary: no WKWebView symbols: pass
- binary: no SFSafariViewController symbols: pass
- binary: doesn't link Network.framework: pass
- binary: doesn't link WebKit.framework: pass
- binary: doesn't link SafariServices.framework: pass
- binary: doesn't link CloudKit.framework: pass
- binary: bundle ID is app.whataiknows: pass
- binary: display name is What AI Knows: pass
- binary: version is 1.0: pass
- binary: ITSAppUsesNonExemptEncryption is false: pass
- binary: NSFaceIDUsageDescription is set: pass
- binary: iPhone only (UIDeviceFamily [1]): pass
- binary: no NSAppTransportSecurity: pass
- binary: no UIBackgroundModes: pass
- binary: all 3 UIAppFonts are in the bundle: pass
- binary: PrivacyInfo.xcprivacy is in the bundle and valid: pass
- binary: NSPrivacyTracking is false: pass
- binary: NSPrivacyCollectedDataTypes is empty: pass
- binary: required-reason API NSPrivacyAccessedAPICategoryUserDefaults: not used: pass
- binary: required-reason API NSPrivacyAccessedAPICategoryFileTimestamp: not used: pass
- binary: required-reason API NSPrivacyAccessedAPICategoryDiskSpace: not used: pass
- binary: required-reason API NSPrivacyAccessedAPICategorySystemBootTime: not used: pass
- binary: share extension is embedded: pass
- binary: share extension: no NSURLSession symbols: pass
- binary: share extension: no NWConnection symbols: pass
- binary: share extension: no nw_connection symbols: pass
- binary: share extension: no WKWebView symbols: pass
- binary: share extension: no SFSafariViewController symbols: pass
- binary: share extension doesn't link Network.framework: pass
- binary: share extension doesn't link WebKit.framework: pass
- binary: share extension doesn't link SafariServices.framework: pass
- binary: share extension doesn't link CloudKit.framework: pass
- binary: share extension bundle ID is app.whataiknows.share: pass
- binary: share extension version matches the app: pass
- binary: share extension accepts text and one link: pass
- binary: app and share extension name the App Group group.app.whataiknows: pass
- binary: share extension has a privacy manifest with no tracking: pass
- binary: app icon has no alpha channel: pass
- release behavior test (launch arguments ignored): pass
- app store metadata check: pass

## Result: FAIL

## First error lines
```
xcodebuild.log: IOSurfaceClientSetSurfaceNotify failed e00002c7
xcodebuild.log: 2026-12-12 06:22:01.600369+0000 RememberMeChat[18499:54308] fopen failed for data file: errno = 2 (No such file or directory)
xcodebuild.log: 2026-12-12 06:22:02.037987+0000 RememberMeChat[18499:54308] fopen failed for data file: errno = 2 (No such file or directory)
xcodebuild.log: AUDIT-DETAIL privacy pass 0: Contrast failed for SwiftUI.AccessibilityNode
xcodebuild.log: AUDIT privacy: contrast: Contrast failed [type 48, id '', (20.0, 190.0, 91.0, 16.0), label 'What AI Knows']
xcodebuild.log: /Users/runner/work/RememberMeChat/RememberMeChat/AppUITests/ReleaseAndAuditUITests.swift:138: error: -[RememberMeChatUITests.LightModeAccessibilityAuditTests testPrivacy] : XCTAssertTrue failed - privacy: 1 accessibility issue(s):
xcodebuild.log: contrast: Contrast failed [type 48, id '', (20.0, 190.0, 91.0, 16.0), label 'What AI Knows']
xcodebuild.log: Test Case '-[RememberMeChatUITests.LightModeAccessibilityAuditTests testPrivacy]' failed (41.865 seconds).
xcodebuild.log: Test Suite 'LightModeAccessibilityAuditTests' failed at 2026-12-12 06:41:06.405.
xcodebuild.log: /Users/runner/work/RememberMeChat/RememberMeChat/AppUITests/SmokeUITests.swift:272: error: -[RememberMeChatUITests.SmokeUITests testTimeSliderShowsTheMapAsOfAMonth] : Asynchronous wait failed: Exceeded timeout of 5 seconds, with unfulfilled expectations: "Expect predicate `value == "Mar 2024, 1 thing"` for object "timeSlider" Slider".
xcodebuild.log: Test Case '-[RememberMeChatUITests.SmokeUITests testTimeSliderShowsTheMapAsOfAMonth]' failed (16.142 seconds).
xcodebuild.log: Test Suite 'SmokeUITests' failed at 2026-12-12 06:46:23.517.
xcodebuild.log: Test Suite 'RememberMeChatUITests.xctest' failed at 2026-12-12 06:46:23.518.
xcodebuild.log: Test Suite 'All tests' failed at 2026-12-12 06:46:23.518.
xcodebuild.log: ** TEST FAILED **
```

## Failing tests
```
/Users/runner/work/RememberMeChat/RememberMeChat/AppUITests/ReleaseAndAuditUITests.swift:138: error: -[RememberMeChatUITests.LightModeAccessibilityAuditTests testPrivacy] : XCTAssertTrue failed - privacy: 1 accessibility issue(s):
Test Case '-[RememberMeChatUITests.LightModeAccessibilityAuditTests testPrivacy]' failed (41.865 seconds).
/Users/runner/work/RememberMeChat/RememberMeChat/AppUITests/SmokeUITests.swift:272: error: -[RememberMeChatUITests.SmokeUITests testTimeSliderShowsTheMapAsOfAMonth] : Asynchronous wait failed: Exceeded timeout of 5 seconds, with unfulfilled expectations: "Expect predicate `value == "Mar 2024, 1 thing"` for object "timeSlider" Slider".
Test Case '-[RememberMeChatUITests.SmokeUITests testTimeSliderShowsTheMapAsOfAMonth]' failed (16.142 seconds).
```

## Accessibility audit issues
```
AUDIT privacy: contrast: Contrast failed [type 48, id '', (20.0, 190.0, 91.0, 16.0), label 'What AI Knows']
```

## Slow or retried accessibility audits
```
AUDIT-TIME compare pass 0 (image checks): 25.9 s
AUDIT-TIME privacy pass 0 (image checks): 27.3 s
```

## Screenshots
- 01-first-run.png
- 02-map.png
- 03-map-claude.png
- 04-detail.png
- 05-add.png
- 06-grade.png
- 07-card.png
- 08-profile.png
- 09-data.png
- 10-forget.png
- 11-privacy.png
- 12-facts-chatgpt.png
- 13-request-compose.png
- 14-requests.png
- 15-rights.png
- 16-report-card.png
- 17-map-large-text.png
- 18-about-troubleshooting.png
- 19-review.png
- 20-review-plain-list.png
- 21-grade-large-text.png
- 22-privacy-large-text.png
- 23-request-large-text.png
- 24-you.png
- 25-timeline.png
- 26-sensitive.png
- 27-compare.png
- 28-facts.png
- 29-changes.png
- 30-grade-caught-up.png
- 31-you-large-text.png
- 32-request-facts.png
- 33-first-run-light.png
- 34-map-light.png
- 35-grade-light.png
- 36-you-light.png
- 37-data-light.png
