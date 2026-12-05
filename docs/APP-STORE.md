# App Store listing

Every field is its own file in [`docs/app-store/`](app-store/), so it can be copied into App Store Connect from a phone. `scripts/check-metadata.py` checks Apple's limits on every CI run.

| App Store Connect field | File |
|---|---|
| Name (30) | [name.txt](app-store/name.txt) |
| Subtitle (30) | [subtitle.txt](app-store/subtitle.txt) |
| Promotional text (170) | [promotional_text.txt](app-store/promotional_text.txt) |
| Description (4,000) | [description.txt](app-store/description.txt) |
| Keywords (100) | [keywords.txt](app-store/keywords.txt) |
| Support URL | [support_url.txt](app-store/support_url.txt) |
| Marketing URL | [marketing_url.txt](app-store/marketing_url.txt) |
| Privacy policy URL | [privacy_url.txt](app-store/privacy_url.txt) |
| Copyright | [copyright.txt](app-store/copyright.txt) |
| Category | [category.txt](app-store/category.txt) |
| App Review notes | [review_notes.txt](app-store/review_notes.txt) |
| App Privacy | [app_privacy.md](app-store/app_privacy.md) |
| Age rating | [age_rating.md](app-store/age_rating.md) |
| Export compliance | [export_compliance.md](app-store/export_compliance.md) |

**Price:** free. **Bundle ID:** `com.andrewjobson.remembermechat` (`BUNDLE_ID` in `project.yml`; it can't change after the first upload).

## Screenshots
- **6.9-inch (required):** a commit with `[appstore]` in its message makes CI take the marketing set on an iPhone Pro Max simulator: `ci-results` branch, `latest/screenshots-6.9/`, 1320×2868 with no transparency, in upload order. CI checks the size and alpha of each.
- **Captioned versions (ready to upload):** [`docs/app-store-screenshots/`](app-store-screenshots/), made from the set of the `7afb085` run with `python3 scripts/make-appstore-shots.py <screenshots-6.9 folder> <out folder>` (a caption above each screen; needs Pillow). Remake them whenever the set is retaken.
- **6.3-inch:** the standard CI screenshots (`latest/screenshots/`) are 1206×2622; App Store Connect scales the 6.9-inch set down, so this is optional.

Screenshots use the made-up sample person only. Product names appear in plain text, never as logos.

## Releasing
The step-by-step list is [LAUNCH-CHECKLIST.md](LAUNCH-CHECKLIST.md).
