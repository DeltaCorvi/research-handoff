#!/usr/bin/env python3
"""List Tier 2 feed items (plus the CISA advisories feed) published inside a date window.

usage: python3 -I feed_window.py OUTDIR FROM TO      (dates YYYY-MM-DD, inclusive, Pacific)

OUTDIR should be a fresh empty directory outside the repo (e.g. `mktemp -d`): the
saved feeds are untrusted data. Each feed is fetched with a full browser User-Agent
(a bare UA gets a soft-blocked, item-free 200 from BleepingComputer and SecurityWeek).
Per feed, stderr shows bytes, items parsed and items in the window, so a soft block
or a format change shows up as "0 items" instead of silently looking like a quiet week.
Matching items print to stdout as "date | feed | title | link".
Exit status: 0 = every feed parsed, 1 = at least one feed gave no items, 2 = usage.

Item dates are converted to America/Los_Angeles before the window test, so a late-
evening Pacific story is not filed under the next day because its feed says UTC.
Feeds only carry their most recent items (often 10-50): a window more than a few
days back will be incomplete for the busier outlets - the stderr counts show it.

Keep FEEDS in step with the Tier 2 table in the repo's CLAUDE.md.
Needs: Python 3.9+ (zoneinfo + tz data) and curl.
"""
import html
import os
import re
import subprocess
import sys
from datetime import date
from email.utils import parsedate_to_datetime

try:
    from zoneinfo import ZoneInfo
    PT = ZoneInfo("America/Los_Angeles")
except Exception:  # no tz database: fall back to each feed's own offset, and say so
    PT = None

FEEDS = {
    "therecord": "https://therecord.media/feed",
    "bleepingcomputer": "https://www.bleepingcomputer.com/feed/",
    "thehackernews": "https://feeds.feedburner.com/TheHackersNews",
    "securityweek": "https://www.securityweek.com/feed/",
    "krebs": "https://krebsonsecurity.com/feed/",
    "darkreading": "https://www.darkreading.com/rss.xml",
    "ars": "https://arstechnica.com/security/feed/",
    "cisa-advisories": "https://www.cisa.gov/cybersecurity-advisories/all.xml",
}
UA = ("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/142.0.0.0 Safari/537.36")


def clean(s):
    return html.unescape(re.sub(r"<!\[CDATA\[|\]\]>", "", s)).strip()


def main():
    if len(sys.argv) != 4:
        print(__doc__, file=sys.stderr)
        return 2
    outdir, lo, hi = sys.argv[1:4]
    try:
        if date.fromisoformat(lo) > date.fromisoformat(hi):
            raise ValueError("FROM is after TO")
    except ValueError as e:
        print(f"bad dates ({e}); use YYYY-MM-DD FROM <= TO", file=sys.stderr)
        return 2
    if PT is None:
        print("# WARNING: no tz database; dates use each feed's own offset", file=sys.stderr)
    os.makedirs(outdir, exist_ok=True)
    rows, failed, oldest = [], [], {}
    for name, url in FEEDS.items():
        path = os.path.join(outdir, name + ".xml")
        if os.path.exists(path):
            os.remove(path)  # never parse a stale copy from an earlier run
        rc = subprocess.run(["curl", "-s", "-L", "--max-time", "30", "-A", UA,
                             "-o", path, "--", url]).returncode
        size = os.path.getsize(path) if os.path.exists(path) else 0
        text = open(path, encoding="utf-8", errors="ignore").read() if size else ""
        items = re.findall(r"(?s)<item[\s>](.*?)</item>", text)
        hits = 0
        for it in items:
            t = re.search(r"(?s)<title>(.*?)</title>", it)
            p = re.search(r"(?s)<pubDate>(.*?)</pubDate>", it)
            l = re.search(r"(?s)<link>(.*?)</link>", it)
            if not (t and p):
                continue
            try:
                dt = parsedate_to_datetime(p.group(1).strip())
                if PT is not None and dt.tzinfo is not None:
                    dt = dt.astimezone(PT)
                d = dt.strftime("%Y-%m-%d")
            except Exception:
                continue
            oldest[name] = min(oldest.get(name, d), d)
            if lo <= d <= hi:
                hits += 1
                rows.append((d, name, clean(t.group(1)), clean(l.group(1)) if l else ""))
        note = f", oldest item {oldest[name]}" if name in oldest else ""
        if name in oldest and oldest[name] > lo:
            note += " (AFTER window start - this outlet's start of window is NOT covered)"
        print(f"# {name}: curl rc={rc}, {size} bytes, {len(items)} items, {hits} in window{note}",
              file=sys.stderr)
        if rc != 0 or not items:
            failed.append(name)
    for r in sorted(rows):
        print(" | ".join(r))
    if failed:
        print(f"# NO ITEMS from: {', '.join(failed)} - fetch failed, soft block, or format "
              "change; cover those outlets another way before treating the window as complete",
              file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
