#!/bin/sh
# Checks that every agent's docs page (the table in bin/rex-tab-sync, `rex-tab-sync agents --tsv`) still loads. Needs
# network access. Prints the HTTP status per page; exits 1 if any page doesn't answer 200.
#
#   tests/check-agent-docs.sh
#
# A page that loads can still have changed: when an agent releases a new major version, read its page and compare it
# with the adapter (see README.md, Maintenance).
root=$(cd "$(dirname "$0")/.." && pwd -P)
list=$("$root/bin/rex-tab-sync" agents --tsv) || { echo "check-agent-docs: couldn't read the agent list" >&2; exit 2; }
tab=$(printf '\t')
echo "$list" | {
  bad=0
  while IFS=$tab read -r name _label _what _how url; do
    code=$(curl -sL -o /dev/null -m 20 -A 'Mozilla/5.0 (link check)' -w '%{http_code}' "$url")
    printf '%-9s %s %s\n' "$name" "$code" "$url"
    [ "$code" = 200 ] || bad=1
  done
  exit $bad
}
