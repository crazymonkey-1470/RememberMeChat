# Check the privacy claims yourself

What AI Knows says it collects nothing and has no internet code. You don't have to take that on trust.

## On your iPhone
Turn on **Settings › Privacy & Security › App Privacy Report**, use What AI Knows for a few days, then open the report. What AI Knows should show no network activity.

In the app, **Your data › Troubleshooting** shows whether your data file is encrypted while your iPhone is locked.

## In the source code
The app is open source: [github.com/crazymonkey-1470/RememberMeChat](https://github.com/crazymonkey-1470/RememberMeChat).
- `scripts/check-privacy.sh` fails if the app's code uses networking, web views, analytics or third-party packages.
- `scripts/check-binary.sh` checks the built app itself: no networking or web symbols or frameworks, no background modes, and a privacy manifest that declares no tracking and no collected data.

## What CI checks on every commit
Every change runs those two checks, the app's unit and UI tests (including an accessibility audit and a contrast test), a Release build, and a check that launch options used for testing do nothing in the Release app. The results are published on the repo's `ci-results` branch.

## What it can't prove
These checks show what the app does. They can't show what an AI company does with what you told it; that's what the AI pages and your privacy rights are for.
