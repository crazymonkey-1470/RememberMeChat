# App Privacy

**Answer: Data Not Collected.**

RememberMeChat has no account, no servers, no analytics and no third-party code, and the app contains no networking code, so nothing a person enters can leave their iPhone through the app. Everything is stored in the app's own container on the device, protected by iOS file protection. Emails the person chooses to send go through their own Mail app, and shared images through the iOS share sheet; the person sends those themselves, so they aren't collection by the developer. `PrivacyInfo.xcprivacy` declares no tracking, no tracking domains and no collected data types, and CI checks the built app for networking symbols on every run.
