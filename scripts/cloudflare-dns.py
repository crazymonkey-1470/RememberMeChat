#!/usr/bin/env python3
"""Points whataiknows.app at GitHub Pages in Cloudflare DNS (the records in docs/CUSTOM-DOMAIN.md).

Usage: CLOUDFLARE_API_TOKEN=... python3 scripts/cloudflare-dns.py
Runs from the Release workflow (release/request.txt, task "dns"). The token needs Zone › DNS › Edit and
Zone › Zone › Read for whataiknows.app. It is never printed.

For the apex and www it keeps the GitHub Pages records, adds any that are missing, turns Cloudflare's proxy off
on them (GitHub must see the requests to issue the HTTPS certificate) and removes other A, AAAA and CNAME
records on those two names, which would send visitors elsewhere. Mail (MX) and TXT records are left alone.
"""
import ipaddress
import json
import os
import sys
import urllib.error
import urllib.request

API = "https://api.cloudflare.com/client/v4"
ZONE = "whataiknows.app"
WWW = "www." + ZONE
PAGES_HOST = "crazymonkey-1470.github.io"
WANTED = ([("A", ZONE, ip) for ip in ("185.199.108.153", "185.199.109.153", "185.199.110.153", "185.199.111.153")]
          + [("AAAA", ZONE, ip) for ip in ("2606:50c0:8000::153", "2606:50c0:8001::153", "2606:50c0:8002::153",
                                           "2606:50c0:8003::153")]
          + [("CNAME", WWW, PAGES_HOST)])


def call(method, path, body=None):
    token = os.environ.get("CLOUDFLARE_API_TOKEN", "")
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        try:
            detail = json.load(e)
            errors = "; ".join(f"{x.get('code')}: {x.get('message')}" for x in detail.get("errors", []))
        except Exception:
            errors = e.reason
        raise SystemExit(f"error: {method} {path.split('?')[0]} failed with HTTP {e.code}: {errors}")


def norm(rtype, content):
    content = content.strip().rstrip(".").lower()
    if rtype in ("A", "AAAA"):
        try:
            return str(ipaddress.ip_address(content))
        except ValueError:
            return content
    return content


def main():
    if not os.environ.get("CLOUDFLARE_API_TOKEN"):
        sys.exit("error: CLOUDFLARE_API_TOKEN isn't set. Add it under the repo's Settings › Secrets and variables › Actions.")
    zones = call("GET", f"/zones?name={ZONE}").get("result", [])
    if not zones:
        sys.exit(f"error: the token can't see the zone {ZONE}. Give it Zone › Zone › Read and Zone › DNS › Edit for that zone.")
    zone_id = zones[0]["id"]
    print(f"zone {ZONE}: found")
    records = call("GET", f"/zones/{zone_id}/dns_records?per_page=500").get("result", [])
    wanted = {(t, n, norm(t, c)) for t, n, c in WANTED}
    have = set()
    for r in records:
        name, rtype = r["name"].lower(), r["type"]
        if name not in (ZONE, WWW) or rtype not in ("A", "AAAA", "CNAME"):
            continue
        key = (rtype, name, norm(rtype, r["content"]))
        if key in wanted and key not in have:
            have.add(key)
            if r.get("proxied"):
                call("PATCH", f"/zones/{zone_id}/dns_records/{r['id']}", {"proxied": False})
                print(f"kept {rtype} {name} {r['content']} and turned the proxy off")
            else:
                print(f"kept {rtype} {name} {r['content']}")
        else:
            call("DELETE", f"/zones/{zone_id}/dns_records/{r['id']}")
            print(f"removed {rtype} {name} {r['content']} (not GitHub Pages)")
    for t, n, c in WANTED:
        if (t, n, norm(t, c)) not in have:
            call("POST", f"/zones/{zone_id}/dns_records", {"type": t, "name": n, "content": c, "ttl": 1, "proxied": False})
            print(f"added {t} {n} {c}")
    mx = [r for r in records if r["type"] == "MX" and r["name"].lower() == ZONE]
    print("mail (MX) records: " + (f"{len(mx)} present" if mx else
          "none yet. Turn on Email Routing in Cloudflare so support@whataiknows.app receives mail (docs/CUSTOM-DOMAIN.md step 5)."))
    print("DNS for GitHub Pages is set. GitHub issues the HTTPS certificate within minutes to an hour.")


if __name__ == "__main__":
    main()
