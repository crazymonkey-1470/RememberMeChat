# Weekly source check

Checked 45 source links on 2026-12-08 02:57 (UTC). ok 38, broken 1, moved 3, couldn't check 3, changed 0.

This is the first run, so nothing is marked as changed yet.

## Broken (1)
The page is gone or the site failed. Find the new page, or a new source, and update the data file.
- https://njconsumeraffairs.gov/ocp/Pages/NJ-Data-Privacy-Law-FAQ.aspx (HTTP 404). Used in: jurisdictions.json › us-nj

## Moved (3)
The address now leads to a different site. Check that it's still the company's own page.
- https://copilot.microsoft.com (HTTP 200; now at https://copilot.com/). Used in: services.json › copilot
- https://x.ai/legal/faq (HTTP 200; now at https://spacexsi.com/legal/faq). Used in: services.json › grok
- https://x.ai/privacy-portal (HTTP 200; now at https://spacexsi.com/privacy-portal). Used in: services.json › grok

## Changed (needs a human look) (0)
None.

## Couldn't check (3)
The site refused a script (often 403 or 429) or timed out. That isn't an error; check these by hand now and then.
- https://claude.ai (HTTP 403). Used in: services.json › claude
- https://help.x.com/using-x/about-grok (HTTP 403). Used in: services.json › grok
- https://privacy.openai.com (HTTP 403). Used in: services.json › chatgpt

How to act on this: [docs/FACTS-REVIEW.md](https://github.com/crazymonkey-1470/RememberMeChat/blob/HEAD/docs/FACTS-REVIEW.md).
