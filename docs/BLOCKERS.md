# Blockers

## No `main` branch to open the pull request into (resolved: waived by Andrew)
- **Resolution (2026-12-05):** Andrew chose to work without `main` and without a pull request for now. `claude/ios-v1-x5yw7z` is the default branch. Links use `blob/HEAD`, which always means the default branch. To get a `main` later, rename the default branch on GitHub (Settings › Branches).
- **What:** The GitHub repo was empty when the session started: no `main`, no workflow file. Section 14.5 asks for a pull request into `main`.
- **Tried:** Pushing the first commit ("Add overnight brief") to `main` so the PR has a base. The session's permission policy refused pushes to any branch but the working branch.
- **If a pull request is wanted later:** create `main` from the first commit of `claude/ios-v1-x5yw7z` (`99879ab`, "Add overnight brief"), for example on GitHub: Branches › New branch › name `main`, source `claude/ios-v1-x5yw7z`, then reset it to that first commit; or locally `git push origin 99879ab:refs/heads/main`. Then set `main` as the default branch and open the pull request from `claude/ios-v1-x5yw7z` (the body is in `docs/OVERNIGHT-REPORT.md`).

## Overnight audit (2026-12-07): things only you can do
- ~~**DNS for whataiknows.app.**~~ Resolved 2026-12-10: the records point at GitHub Pages, the certificate is approved and HTTPS is enforced (Release workflow site check, run 48470743376). The domain has Cloudflare nameservers but no A/AAAA records, so the site, the privacy URL and the support URL don't load yet. Add the records in `docs/CUSTOM-DOMAIN.md`, then tick Enforce HTTPS. Not done by Claude: it's an account action outside the repo.
- ~~**Organization enrollment (D-U-N-S) for Jobson Consulting Services LLC.**~~ Resolved 2026-12-10: Andrew enrolled as an individual instead, so no D-U-N-S is needed. The repo, site and app now say "one independent developer" and "The What AI Knows authors" instead of the LLC; the App Store shows Andrew's name as the seller.
- **Pillow wasn't installed on this Mac.** Captioning the App Store screenshots needs it, and installing packages here needs your OK. Instead, CI now installs it on the runner in a throwaway venv and captions the set (`scripts/ci.sh`). If you want it locally: `python3 -m venv /tmp/v && /tmp/v/bin/pip install pillow`.
- **Launch time wasn't measured properly.** Running Instruments together with the Simulator stalled this 8 GB Mac for about 2.5 hours (03:55 to 06:25). `leaks` found no leaks at 07:34, but launch time needs the phone (`docs/DEVICE-TEST.md` step 18).
