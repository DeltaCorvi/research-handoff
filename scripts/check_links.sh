#!/usr/bin/env bash
# Check every external link in one or more HTML pages.
# usage: check_links.sh page.html [more.html ...]
# Prints a status histogram, then every non-200 link. Read the result this way:
#   404 / 410      dead link - replace it; drop any claim that rested only on it
#   403 / 429      usually bot-blocking or rate limiting by the news site; open by hand if unsure
#   5xx / 000      transient or blocked; re-run before acting
# Needs: bash, curl, grep -E, sed, sort, xargs (GNU or BSD/macOS).
#
# Links on a handoff page are copied from untrusted sources. Each URL is passed to
# curl as an argument ("$1"), never pasted into shell text: an href containing
# $(...) or backticks must not run.
set -uo pipefail
if [ $# -eq 0 ]; then
  echo "usage: $0 page.html [more.html ...]" >&2
  exit 2
fi
for f in "$@"; do
  [ -r "$f" ] || { echo "cannot read: $f" >&2; exit 2; }
done
command -v curl >/dev/null || { echo "curl not found" >&2; exit 2; }

UA='Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/142.0.0.0 Safari/537.36'
tmp=$(mktemp)
urls=$(mktemp)
trap 'rm -f "$tmp" "$urls"' EXIT

# Double- and single-quoted hrefs; &amp; decoded so the URL fetched is the one a browser follows.
grep -ohE "href=(\"https?://[^\"]+\"|'https?://[^']+')" "$@" \
  | sed -E "s/^href=[\"']//; s/[\"']\$//; s/&amp;/\\&/g" \
  | LC_ALL=C sort -u > "$urls" || true

n=$(wc -l < "$urls" | tr -d ' ')
if [ "$n" -eq 0 ]; then
  echo "0 external links found"
  exit 0
fi

tr '\n' '\0' < "$urls" \
  | xargs -0 -P 12 -n 1 sh -c \
      'c=$(curl -s -o /dev/null -L --max-time 20 -A "$0" -w "%{http_code}" -- "$1"); printf "%s %s\n" "${c:-000}" "$1"' \
      "$UA" > "$tmp"

echo "$n unique links"
awk '{print $1}' "$tmp" | sort | uniq -c
grep -v '^200 ' "$tmp" | sort || true
