#!/bin/bash
# Installs every RetroPie package the console had.  One package: 40-emulators.sh <id>
. "$(dirname "$0")/lib.sh"
[ -x "$RPS/retropie_packages.sh" ] || die "run step 30 first"
LIST="$SET/manifest/retropie-packages.tsv"; FAILED="$HOME_PI/handheld-failed-packages.txt"; : > "$FAILED"

installed() { local k; for k in supplementary emulators libretrocores ports; do [ -d "/opt/retropie/$k/$1" ] && return 0; done; return 1; }
add() {
  installed "$1" && { ok "$1 already installed"; return; }
  local mode=_source_; [ "$2" = binary ] && mode=_auto_
  say "Installing $1"
  sudo "$RPS/retropie_packages.sh" "$1" "$mode" < /dev/null
  if installed "$1"; then ok "$1"; else warn "$1 failed"; echo "$1" >> "$FAILED"; fi
}

if [ $# -gt 0 ]; then for id in "$@"; do add "$id" source; done
elif [ -f "$LIST" ]; then
  while IFS=$'\t' read -r kind id origin _ <&3; do
    case "$kind" in ''|'#'*) continue;; esac
    add "$id" "$origin"
  done 3< "$LIST"
else
  warn "no saved package list yet: installing only $DEFAULT_MODULES"
  for id in $DEFAULT_MODULES; do add "$id" source; done
fi
if [ -s "$FAILED" ]; then warn "failed: $(tr '\n' ' ' < "$FAILED")"; echo "         logs are in $RPS/logs; run this step again to retry"
else rm -f "$FAILED"; fi
say "Step 40 done"
