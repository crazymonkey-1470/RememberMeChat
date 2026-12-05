# Export compliance

- Does the app use encryption? Only Apple's built-in file protection (iOS Data Protection), which is exempt.
- Non-exempt encryption: **No.**
- `ITSAppUsesNonExemptEncryption` is `NO` in Info.plist (CI checks it), so App Store Connect won't ask about it for each build.
