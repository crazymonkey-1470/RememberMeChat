# The site on whataiknows.app

Done already: GitHub Pages is on (source: GitHub Actions), its custom domain is `whataiknows.app`, and the app, the listing and the site point there (step 4). Left for you: steps 1 and 2, then ticking **Enforce HTTPS** in step 3. Until the DNS records exist, the old github.io address redirects to a domain that doesn't answer yet, so add them soon. GitHub sends www.whataiknows.app to whataiknows.app once both are set up below.

## 1. Verify the domain with GitHub (stops anyone else using it on GitHub Pages)
github.com › your picture › **Settings** › **Pages** › **Add a domain** › type `whataiknows.app` › **Add domain**. GitHub shows a TXT record. Add it in Cloudflare (step 2), then come back and tap **Verify**.

## 2. DNS records in Cloudflare
With the `CLOUDFLARE_API_TOKEN` secret set, the Release workflow's `dns` task (`scripts/cloudflare-dns.py`) adds these for you, except the optional TXT record.
Cloudflare › your domain › **DNS** › **Records** › **Add record**, once per row. Set **Proxy status** to **DNS only** (grey cloud) for all of them, so GitHub can issue the HTTPS certificate.

| Type  | Name  | Content |
|-------|-------|---------|
| A     | @     | 185.199.108.153 |
| A     | @     | 185.199.109.153 |
| A     | @     | 185.199.110.153 |
| A     | @     | 185.199.111.153 |
| AAAA  | @     | 2606:50c0:8000::153 |
| AAAA  | @     | 2606:50c0:8001::153 |
| AAAA  | @     | 2606:50c0:8002::153 |
| AAAA  | @     | 2606:50c0:8003::153 |
| CNAME | www   | crazymonkey-1470.github.io |
| TXT   | (as GitHub shows, `_github-pages-challenge-crazymonkey-1470`) | (the value GitHub shows) |

## 3. Point the site at it
github.com/crazymonkey-1470/RememberMeChat › **Settings** › **Pages** › **Custom domain** › `whataiknows.app` › **Save**. When the DNS check passes (minutes to a few hours), tick **Enforce HTTPS**.

With "GitHub Actions" as the source, there's no CNAME file to add: the setting above is enough.

## 4. Point the app and the listing at it
```sh
scripts/set-site-url.sh https://whataiknows.app
```
This rewrites `docs/app-store/privacy_url.txt`, `support_url.txt`, `marketing_url.txt`, the app's privacy link and its test. Run the tests, commit, and push. The old github.io address keeps redirecting to the new one.

## 5. Make support@whataiknows.app receive mail
The privacy policy, Help page and app all give this address, and Apple may write to it, so it has to work. Free with Cloudflare: your domain › **Email** › **Email Routing** › **Get started** › custom address `support` › destination: your own inbox › **Create and continue** › confirm the email Cloudflare sends you › **Add records and enable** (Cloudflare adds the MX and TXT records itself). Then send a test message to support@whataiknows.app.
