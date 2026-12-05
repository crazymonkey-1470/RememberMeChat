# Blockers

## No `main` branch to open the pull request into (resolved: waived by Andrew)
- **Resolution (2026-12-05):** Andrew chose to work without `main` and without a pull request for now. `claude/ios-v1-x5yw7z` is the default branch. Links use `blob/HEAD`, which always means the default branch. To get a `main` later, rename the default branch on GitHub (Settings › Branches).
- **What:** The GitHub repo was empty when the session started: no `main`, no workflow file. Section 14.5 asks for a pull request into `main`.
- **Tried:** Pushing the first commit ("Add overnight brief") to `main` so the PR has a base. The session's permission policy refused pushes to any branch but the working branch.
- **If a pull request is wanted later:** create `main` from the first commit of `claude/ios-v1-x5yw7z` (`99879ab`, "Add overnight brief"), for example on GitHub: Branches › New branch › name `main`, source `claude/ios-v1-x5yw7z`, then reset it to that first commit; or locally `git push origin 99879ab:refs/heads/main`. Then set `main` as the default branch and open the pull request from `claude/ios-v1-x5yw7z` (the body is in `docs/OVERNIGHT-REPORT.md`).
