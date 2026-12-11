# Device test

## Install it yourself with a free Personal Team (about 15 minutes, before TestFlight)

This puts a Debug build on your iPhone from your Mac, with no paid membership. It installs as its own app
(`app.whataiknows.dev`), so it never claims the real IDs (`app.whataiknows`, `.share`, `group.app.whataiknows`) that
the company account registers for TestFlight. The two can sit side by side; they don't share data.

1. **Mac tools.** Xcode 26 from the App Store, then in Terminal: `brew install xcodegen`.
2. **Sign in.** Xcode › Settings › Accounts › **+** › Apple Account › sign in. A team named "*Your Name* (Personal Team)" appears.
3. **A signing certificate.** In the same window, select that team › **Manage Certificates…** › **+** › **Apple Development** › Done.
4. **Your team ID.** In Terminal: `security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject`. The ten characters after `OU=` are your team ID.
5. **Put it where the project reads it.** In the repo folder: `cp Config/Local.xcconfig.example Config/Local.xcconfig`, open `Config/Local.xcconfig` and replace `YOUR_TEAM_ID` with your team ID. The file is gitignored, so it never goes to GitHub, and `xcodegen generate` keeps it.
6. **Make the project.** `xcodegen generate && open RememberMeChat.xcodeproj`.
7. **Phone ready.** Plug in the iPhone, unlock it and tap **Trust**. On the iPhone: Settings › Privacy & Security › **Developer Mode** › on, and restart when asked.
8. **Run.** In Xcode, pick your iPhone at the top (next to the RememberMeChat scheme) and press **⌘R**. *Xcode signs both targets with your Personal Team and installs "What AI Knows".*
9. **Trust yourself.** The first launch says "Untrusted Developer": on the iPhone, Settings › General › **VPN & Device Management** › your Apple Account › **Trust**. Open the app again.
10. **Then** do steps 2 to 17 below with this build (step 1 is for TestFlight).

What a free team can't do: the app stops opening after 7 days (press ⌘R again to renew), a free team can have 3 apps on
a phone and 10 App IDs a week, and it can't upload to TestFlight. If Xcode stops at step 8 with "Personal development
teams … do not support the App Groups capability", send that message to Claude Code: the share extension needs the
App Group, and Claude Code couldn't confirm from Apple's capability table whether a free team can sign it.

## On TestFlight (about 20 minutes)

Do these in order on your iPhone, with the TestFlight build. Each step says what should happen. If something doesn't, note the step number and what you saw.

1. **Install.** TestFlight app › What AI Knows › Install. *The app installs and opens to "What do your AIs know about you?".*
2. **First run.** Look at the first screen. *The map animates in; "Add your first AI" and "Try a sample person" are there.*
3. **Sample person.** Tap **Try a sample person**. *"13 facts from 3 AIs" and a "Sample person · Clear sample" bar.* Tap **Clear sample**. *Back to the first screen.*
4. **Airplane mode on** (Control Center). Use the app for the rest of this list in airplane mode, except step 9's Mail. *Everything works offline.*
5. **Import from one real AI.** Follow steps 1 to 5 of `REAL-AI-TEST.md` for one AI. *Review before adding lists the facts; Add puts them on the map.*
6. **Encryption.** Map › the gear at the top right (**Your data**; in the newest build, **You › Settings**) › scroll to **Troubleshooting**. *"Encrypted when your iPhone is locked: Yes". If it says "No", note what Lock says.*
7. **Face ID lock.** Your data › turn **Lock with Face ID** on. Swipe home, wait 5 seconds, open the app. *It asks for Face ID before showing anything. Open a fact, swipe home and come back: it asks again, and nothing shows behind the lock.*
8. **App switcher cover.** With a fact open, swipe up and hold to see the app switcher. *The app's card shows the cover, not your facts.*
9. **Email.** Turn airplane mode off for this step. Privacy (in the newest build, **You › Privacy**) › an AI › **Start a request** › Preview:
   - with an Apple Mail account set up: **Send email** opens the Mail sheet with the address filled in;
   - with only Gmail (or no Mail account): **Send email** opens your mail app through a `mailto:` link;
   - **Copy request** copies the letter (paste it in Notes to check).
   Turn airplane mode back on.
10. **Test reminder.** Your data › Troubleshooting › **Send a test reminder in 10 seconds**. Allow notifications. *A "What AI Knows test reminder" arrives within 10 seconds, even with the app open.*
11. **Backup and restore.** Your data › **Export backup** › Save to Files. Then **Delete everything** and confirm. *The first screen shows.* Tap **Restore from a backup** › **Restore from backup** › pick the file. *Your map is back.*
12. **Share cards.** Grade a few facts, then tap **Share my results** and share the card to **Photos** and to **Messages** (yourself). *The image saves and sends, and shows no fact you said was true.*
13. **Largest text.** Settings › Accessibility › Display & Text Size › Larger Text › on, slider all the way right. *Map, Grade, Privacy and a request still work; buttons aren't cut off; you can scroll to every main button.* Set it back.
14. **VoiceOver, quickly.** Settings › Accessibility › VoiceOver on (or triple-click the side button if set). On **Map** and **Grade**, swipe through. *Every button and fact is read out with a sensible name.* Turn it off.
15. **Share a reply.** In Notes, type a line of text, select it › **Share** › **What AI Knows** (under More if it's not shown). *It says "Saved" and "Open What AI Knows to review". Tap Done, open What AI Knows: Add shows "Review before adding" (or says it doesn't look like a reply, for plain text). Then share a real reply from an AI app the same way.*
16. **Open with the prompt.** Turn airplane mode off. Add an AI › **ChatGPT** › **Open ChatGPT**. *ChatGPT opens a new chat with the prompt in it (it may send it straight away). If it opens without the prompt, paste: it's on the clipboard.* Do the same with **Claude**. Note for each whether the prompt arrived, so Claude Code can keep or drop the prefill link.
    - **Each AI's app, not the website.** With the app installed, tap **Open** for **Gemini**, **Grok** and **Copilot** too. *Each opens its own app, not Safari. Gemini opens without the prompt: paste it.* Then, after grading, Grade › **Check its settings** › **Open ChatGPT** (and Claude, Gemini). *The app opens, not the website.* Note any that open Safari or nothing: each tries a few ways into the app, some of them unconfirmed (`AppLinks` in Prompts.swift), and Claude Code can fix the ones that miss.
17. **A few days later:** Settings › Privacy & Security › **App Privacy Report** (turn it on first if it's off). *What AI Knows shows no network activity.*
18. **Launch time and leaks (with Xcode, optional).** Not measured in the overnight audit: Instruments stalled the 8 GB Mac. With the phone plugged in, Xcode › Product › Profile › **App Launch**: *a cold launch to the map well under 1 second.* Then Profile › **Leaks**, open Map, Grade, Privacy and Your data, and import a reply: *no leaks flagged in the app's own code.* After TestFlight, Xcode › Window › Organizer › Launches shows real launch times.
