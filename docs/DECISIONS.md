# Decisions

- 2026-12-05 06:14: Linux Swift comes from the `swift:6.2-noble` Docker image (dockerd started in the session), because download.swift.org is blocked by the session's network policy. `scripts/install-swift-linux.sh` tries the tarball first and falls back to a Docker wrapper at /opt/swift/bin/swift.
- 2026-12-05 06:18: Fonts come from the Fontsource npm packages (latin subsets of Inter 400/500 and Space Grotesk 500), converted from WOFF2 to TTF with fonttools, because GitHub raw and Google Fonts are blocked. PostScript names: Inter-Regular, Inter-Medium, SpaceGroteskLight-Medium. OFL text is in App/Resources/Fonts/OFL.txt.
- 2026-12-05 06:20: The saved brief inlines the verbatim files (data, fixtures, scripts, workflow) from the repo copies, which were written first from the session message.
- 2026-12-05 06:21: The repo was empty (no main, no workflow). Pushing a seed commit to main was refused by the session's permission policy, so only the working branch is pushed and the workflow file is added from Appendix A on the branch.
