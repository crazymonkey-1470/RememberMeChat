# Blockers

## No `main` branch to open the pull request into
- **What:** The GitHub repo was empty when the session started: no `main`, no workflow file. Section 14.5 asks for a pull request into `main`.
- **Tried:** Pushing the first commit ("Add overnight brief") to `main` so the PR has a base. The session's permission policy refused pushes to any branch but the working branch.
- **What Andrew should do:** Create `main` from the first commit of `claude/ios-v1-x5yw7z` (`99879ab`, "Add overnight brief"), for example on GitHub: Branches › New branch › name `main`, source `claude/ios-v1-x5yw7z`, then reset it to that first commit; or locally `git push origin 99879ab:refs/heads/main`. Then set `main` as the default branch and open the pull request from `claude/ios-v1-x5yw7z` (the body is in `docs/OVERNIGHT-REPORT.md`).
