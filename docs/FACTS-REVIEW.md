# Keeping the facts current

The app and the site state facts about each AI company and each privacy law. They live in two files:
- `Packages/RMCCore/Sources/RMCCore/Resources/data/services.json` (the AI companies)
- `Packages/RMCCore/Sources/RMCCore/Resources/data/jurisdictions.json` (the laws)

Every Monday, the **Source check** workflow fetches every source link in both files and updates one open issue, **Weekly source check** (label `source-check`). Its state is kept on the `facts-watch` branch; nobody pushes there by hand.

## Each week (about 10 minutes, less when nothing is flagged)
1. **Open the weekly issue.** It has four lists: broken, moved, changed ("needs a human look") and couldn't check.
2. **Read each flagged source.**
   - *Broken:* find the company's or regulator's new page for the same thing, or a new source.
   - *Moved:* check the new address is still the company's own page.
   - *Changed:* read the page and compare it with what the data file says. Most changes are wording or layout; act only when a fact the app states has changed.
   - *Couldn't check:* the site blocks scripts. Open a few of these by hand each month.
3. **Update `services.json` or `jurisdictions.json`.** Keep the plain, short style; product names in plain text. Change the source link too if it moved.
4. **Bump a file's `lastVerified` only after re-checking every entry in it.** A date means "everything in this file was checked on this day", so fixing one fact doesn't earn a new date.
5. **Open a pull request.** CI rebuilds the app, runs the tests and rebuilds the site; the site redeploys after the merge.

## Reports from people
The site's "Report an outdated fact" link opens an issue with the `outdated-fact` label. Treat it like a flagged source: check the linked page yourself before changing anything, then close the issue with a link to the pull request.

## Rules
- Facts come from the company's or regulator's own pages, not from news stories or other apps.
- Say what the company says. Never claim the app deletes anything from a company.
- The rights pages aren't legal advice; keep them as summaries with links.
