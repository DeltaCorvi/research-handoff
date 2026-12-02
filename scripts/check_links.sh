#!/usr/bin/env bash
# Check every link in one or more HTML pages.
# usage: check_links.sh page.html [more.html ...]
# External href/src URLs: prints a status histogram, then every non-200 one (srcset and CSS
# url() are not parsed).
# Local references: relative files (images, other pages) must exist and #anchors must
# resolve; each miss prints MISSING FILE / MISSING ANCHOR.
# Read the external results this way:
#   404 / 410      dead link - replace it; drop any claim that rested only on it
#   403 / 429      usually bot-blocking or rate limiting by the news site; open it in a browser
#   5xx / 000      transient, timed out or blocked; re-run before acting
# Exit status (the last line, VERDICT:, says the same in words):
#   0 = no dead links and no missing local references (403/429 still listed: check by hand)
#   1 = at least one dead link (404/410) or missing local file/anchor: fix before publishing
#   2 = usage error
#   3 = no dead links, but some links got 5xx/000: re-run; do not publish on this result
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

# Double- and single-quoted href= and src= URLs (not srcset or CSS url()); &amp; decoded so the
# URL fetched is the one a browser follows.
grep -ohE "(href|src)=(\"https?://[^\"]+\"|'https?://[^']+')" "$@" \
  | sed -E "s/^(href|src)=[\"']//; s/[\"']\$//; s/&amp;/\\&/g" \
  | LC_ALL=C sort -u > "$urls" || true

n=$(wc -l < "$urls" | tr -d ' ')
if [ "$n" -eq 0 ]; then
  echo "0 external links found"
fi

check_external() {
tr '\n' '\0' < "$urls" \
  | xargs -0 -P 12 -n 1 sh -c \
      'c=$(curl -s -o /dev/null -L --max-time 20 -A "$0" -w "%{http_code}" -- "$1"); printf "%s %s\n" "${c:-000}" "$1"' \
      "$UA" > "$tmp"

echo "$n unique links"
awk '{print $1}' "$tmp" | sort | uniq -c
grep -v '^200 ' "$tmp" | sort || true
}

# Local references: relative src/href files must exist beside the page, and #anchors
# must match an id= or name= on the same page. External links never reach this part.
check_local() {
  local f="$1" dir ref path a bad=0
  dir=$(dirname -- "$f")
  while IFS= read -r ref; do
    case "$ref" in
      ''|'#'|http://*|https://*|mailto:*|tel:*|data:*|javascript:*|//*) continue ;;
      '#'*)
        a="${ref#\#}"
        { grep -qF "id=\"$a\"" -- "$f" || grep -qF "id='$a'" -- "$f" \
          || grep -qF "name=\"$a\"" -- "$f" || grep -qF "name='$a'" -- "$f"; } \
          || { echo "MISSING ANCHOR $f: $ref"; bad=1; } ;;
      *)
        path="${ref%%#*}"; path="${path%%\?*}"
        [ -z "$path" ] && continue
        [ -e "$dir/$path" ] || { echo "MISSING FILE   $f: $ref"; bad=1; } ;;
    esac
  done < <(grep -ohE "(href|src)=(\"[^\"]*\"|'[^']*')" -- "$f" | sed -E "s/^(href|src)=[\"']//; s/[\"']\$//; s/&amp;/\\&/g" | LC_ALL=C sort -u)
  return $bad
}

dead=0; transient=0; manual=0
if [ "$n" -gt 0 ]; then
  check_external
  dead=$(grep -cE '^(404|410) ' "$tmp" || true)
  transient=$(grep -cE '^(000|5[0-9][0-9]) ' "$tmp" || true)
  manual=$(grep -cE '^(403|429) ' "$tmp" || true)
fi
local_bad=0
for f in "$@"; do check_local "$f" || local_bad=1; done
[ "$local_bad" -eq 0 ] && echo "local references: all present"
if [ "$dead" -gt 0 ] || [ "$local_bad" -ne 0 ]; then
  echo "VERDICT: FAIL - $dead dead link(s)$([ "$local_bad" -ne 0 ] && echo ', missing local reference(s)'); fix before publishing"
  exit 1
fi
if [ "$transient" -gt 0 ]; then
  echo "VERDICT: RETRY - $transient link(s) got 5xx/000; re-run before publishing"
  exit 3
fi
echo "VERDICT: PASS$([ "$manual" -gt 0 ] && echo " - $manual link(s) returned 403/429: open them in a browser")"
exit 0
