# Shared by every step. Sourced, not run.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$REPO/config.env"
HOME_PI=/home/pi
RPS="$HOME_PI/RetroPie-Setup"
SET="$REPO/settings"
STAMP="$(date +%Y%m%d-%H%M%S)"

say()  { printf '\n== %s\n' "$*"; }
ok()   { printf '   OK    %s\n' "$*"; }
warn() { printf '   WARN  %s\n' "$*"; }
die()  { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

# Everything here uses /home/pi, as the saved settings do.
[ "$(id -un)" = pi ] || die "run this as the user 'pi', without sudo"
sudo true || die "sudo is needed"

keep_original() { [ -e "$1.before-handheld" ] || sudo cp -p "$1" "$1.before-handheld"; }

# Number of the ALSA card that has this USB ID (it can change between installs)
dac_card() {
  local f
  for f in /proc/asound/card*/usbid; do
    [ -r "$f" ] && [ "$(cat "$f")" = "$DAC_USBID" ] && { f="${f%/usbid}"; echo "${f##*card}"; return 0; }
  done
  return 1
}
