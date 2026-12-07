# Share extension (phase 2, S1)

**Goal:** in any AI app, share a reply to What AI Knows instead of copying and pasting it. The extension saves the reply and says "Open What AI Knows to review". The next time What AI Knows opens, "Review before adding" shows that reply.

Built on the branch `claude/share-extension`, not in the phase 2 pull request.

## How it works
1. **Share sheet.** The `RememberMeShare` extension (bundle ID `$(BUNDLE_ID).share`) appears for text (`NSExtensionActivationSupportsText`) and for one link (`NSExtensionActivationSupportsWebURLWithMaxCount` 1). It reads the first plain-text attachment, or the item's text if there's no attachment. A link on its own (an AI's share-chat button) is never opened or saved: the extension says "That's a link" and asks for the reply's text instead.
2. **Save.** It writes the text to `pending-share.txt` in the App Group container `group.$(BUNDLE_ID)`:
   - with complete file protection (readable only while the iPhone is unlocked);
   - left out of iPhone backups;
   - one share at a time (a newer share replaces it), up to 1 MB (a bigger one is refused, not cut).
3. **Say so.** "Saved / Open What AI Knows to review", with a Done button. Nothing is imported yet, so there's nothing to undo.
4. **Pick it up.** When the app starts or becomes active, `AppModel.takeSharedReply()` reads the file, **deletes it**, switches to Add and closes any open sheet.
5. **Review.** The Add screen fills the paste box, picks the AI the reply names (so a Claude reply shared from anywhere is added as Claude, without a mismatch note), and opens "Review before adding". From there it's exactly a pasted import: refusals, broken replies, the sample person and the replace confirmation all behave the same.

"Delete everything" also deletes a pending share.

## Code
| Piece | Where |
|---|---|
| The store (save, take once, clear) | `Packages/RMCCore/Sources/RMCCore/PendingShare.swift`; tested on Linux in `PendingShareTests` |
| The extension | `ShareExtension/` (UIKit, about 100 lines); it compiles `PendingShare.swift` directly instead of linking RMCCore, so it stays small and carries none of the app's data files |
| App side | `AppModel.takeSharedReply()`, `AddAIScreen.openShared(_:)` and `namedAI(in:registry:)` |
| Tests | `ShareTests` (unit), `SmokeUITests.testSharedReplyOpensReview` (UI, with `-RMCShareFixture`) |
| Checks | `check-privacy.sh` scans `ShareExtension/`; `check-binary.sh` checks the embedded extension: no networking symbols or frameworks, text-only activation, matching version, the App Group key, and its own privacy manifest |

The privacy promises don't change: no network code in the extension, no analytics, nothing leaves the iPhone, and the shared text is handled like a pasted one.

## Signing: what's needed before TestFlight
The App Group is a capability, so it changes signing:
1. **Both App IDs need the App Group capability.** developer.apple.com › Certificates, IDs & Profiles:
   - **Identifiers › +** › App Groups › register `group.app.whataiknows`;
   - register the extension's App ID `app.whataiknows.share` (Explicit);
   - on **both** App IDs (the app and `.share`), tick **App Groups** › Configure › pick the group › Save.
2. **Profiles.** Automatic signing with `-allowProvisioningUpdates` and the Team API key (`testflight.sh`) makes a profile for each App ID once the capability is on. If the archive fails with "doesn't include the com.apple.security.application-groups entitlement", step 1 isn't done.
3. **App Store Connect** needs nothing new: the extension ships inside the app's build.
4. **Simulator and CI:** CI builds for the simulator without signing, so the App Group isn't available there. Debug builds fall back to a folder in the app's temporary directory, which is what the UI test uses. The unsigned Release build only checks that the extension is embedded and clean.

## Review notes
Add to the App Review notes when this ships: "You can also share a reply from an AI app: Share › What AI Knows. The app opens Review before adding anything."

## Not done
- No screenshot of the extension itself (UI tests can't drive another app's share sheet). Check it on a device: in Notes, select text › Share › What AI Knows › Done, then open What AI Knows.
- Images and files aren't accepted; only text.
