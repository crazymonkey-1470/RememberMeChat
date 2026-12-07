# Website follow-up prompt

Andrew's brief for the site, given 2026-12-06. Kept here as the source of truth for the site's design and contents.

---

Website follow-up. Do this after the last prompt.

Domain: https://whataiknows.app only. www should redirect to it, and no links should point to the old github.io address.

1. Make sure the site has everything it needs
- Keep these pages: Home, Your rights, Verify, each AI's page, Help (FAQ plus support@whataiknows.app) and Privacy (with an effective date, Jobson Consulting Services LLC as the operator, and a contact).
- Add: a 404 page; a favicon and apple-touch-icon made from the app icon; theme-color; canonical URLs on https://whataiknows.app; a title and description for every page; Open Graph and Twitter card tags with a 1200x630 share image in the new style; robots.txt and sitemap.xml.
- Home page: what the app does in one line; the 3 steps (copy the prompt, paste the reply, see what it knows); the "nothing leaves your phone" promise with a link to Verify; the App Store screenshots; and "Made by Jobson Consulting Services LLC". Say "Coming soon to the App Store" for now. When I send you the App Store link, add Apple's official App Store badge (unmodified) and the Smart App Banner tag.

2. Design: an original theme mixing The Matrix, cyberpunk and Tron Legacy
- Near-black background. Phosphor green for code-style accents, cyan and orange for glowing lines, and a touch of magenta.
- Falling "digital rain" behind the home page header, made of the app's own words (likes, lives_in, remembered, forgot, 0x...), not the movie's characters. Keep it faint, behind the text.
- Tron touches: thin glowing borders on cards and buttons, cut corners, a perspective grid fading to a horizon under the header, and wide-spaced uppercase headings in Space Grotesk.
- Cyberpunk touches: faint scanlines, a short glitch on the main headline, HUD-style labels like "// 01 HOW IT WORKS", and a blinking cursor.
- Never use the films' names, logos, fonts or characters.
- Keep the site free of JavaScript. The site checker rejects <script> tags, and "no code runs on this site" is part of the privacy pitch. Do the rain, glitch and cursor in CSS only. Self-host the fonts from App/Resources/Fonts; nothing loads from other sites.
- Privacy, Your rights and Help come first for readability: same colors, but no rain or glitch, light text on dark, and body text around 18px.
- Design for iPhone width first. Turn off every animation when prefers-reduced-motion is set, never flash more than 3 times a second, meet WCAG AA contrast, and make every tap target at least 44px.

3. Before pushing
- Build the site, run the site tests and check every link.
- Show me screenshots of Home, Privacy and Help at iPhone size (Safari in the Simulator), and wait for my OK before you push.
