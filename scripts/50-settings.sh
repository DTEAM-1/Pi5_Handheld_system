#!/bin/bash
# Puts my saved settings back. Replaced files are kept in ~/handheld-replaced-<date>
. "$(dirname "$0")/lib.sh"
SRC="$SET/rootfs"
[ -d "$SRC" ] || die "settings/rootfs is empty: run backup.py on the console first, see docs/BACKUP.md"
pgrep -f 'emulationstation/emulationstation' >/dev/null && die "quit EmulationStation first (it rewrites its settings when it closes)"
OLD="$HOME_PI/handheld-replaced-$STAMP"; mkdir -p "$OLD"

FAIL=
# put <saved folder> <target> <owner>
put() {
  [ -d "$SRC$1" ] || return 0
  sudo mkdir -p "$1"
  sudo rsync -rlE --checksum --chown="$2" --backup --backup-dir="$OLD$1" --exclude='*.example' "$SRC$1/" "$1/" \
    && ok "$1" || { warn "$1: copy failed"; FAIL=1; }
}
say "Copying"
put /home/pi pi:pi
put /opt/retropie/configs pi:pi
put /opt/retropie/emulators root:root
put /opt/retropie/supplementary root:root
put /etc root:root
put /usr/local root:root
sudo chown -R pi:pi "$OLD"

say "Adjusting to this machine"
# The saved settings may use the theme under another folder name
ES=/opt/retropie/configs/all/emulationstation
TS=$(sed -n 's/.*name="ThemeSet" value="\([^"]*\)".*/\1/p' "$ES/es_settings.cfg" 2>/dev/null | head -1)
if [ -n "$TS" ] && [ ! -d "/etc/emulationstation/themes/$TS" ] && [ ! -d "$ES/themes/$TS" ]; then
  case "$TS" in
    cygnus-blue-flames*) git clone --depth 1 "$THEME_REPO" "$ES/themes/$TS" && ok "theme: $TS" || warn "theme download failed: $TS";;
    *) warn "theme $TS is not installed: RetroPie-Setup, configuration, esthemes";;
  esac
fi
if N=$(dac_card); then
  for f in "$HOME_PI/.asoundrc" "$HOME_PI/.asoundrc.alsa-direct"; do
    [ -f "$f" ] || continue
    sed -i -E "s/^([[:space:]]*(defaults\.(pcm|ctl)\.card|card)[[:space:]]+)[0-9]+/\1$N/; s/\"(plug)?hw:[0-9]+/\"\1hw:$N/" "$f"; ok "$(basename "$f"): card $N"
  done
  [ -e "$HOME_PI/.asoundrc" ] || { [ -f "$HOME_PI/.asoundrc.alsa-direct" ] && cp "$HOME_PI/.asoundrc.alsa-direct" "$HOME_PI/.asoundrc"; }
else warn "USB audio adapter not found, sound card number not checked"; fi
IP=$(hostname -I | awk '{print $1}')
if [ -n "$IP" ]; then       # addresses are not stored in the repository
  (cd "$SRC" && grep -rlZ __PI_IP__ . 2>/dev/null) | while IFS= read -r -d '' f; do sudo sed -i "s/__PI_IP__/$IP/g" "/${f#./}"; done
fi
F="$HOME_PI/.config/sunshine/sunshine.conf"
[ -f "$F" ] && [ -n "$IP" ] && sed -i -E "s#^(csrf_allowed_origins *= *).*#\1https://$IP:47990#" "$F" && ok "Sunshine: $IP"

sudo systemctl daemon-reload
for s in fan tpa2016; do [ -f "/etc/systemd/system/$s.service" ] && sudo systemctl enable "$s.service" >/dev/null 2>&1; done
if [ -f /etc/systemd/system/traduction-rotation.service ]; then
  D="$HOME_PI/traduction-rotation"
  if [ -f "$D/amont.txt" ] && [ -f "$D/secours.json" ]; then sudo systemctl enable --now traduction-rotation.service && ok "translation relay"
  else
    for f in amont.txt secours.json; do [ -f "$SRC$D/$f.example" ] && [ ! -f "$D/$f" ] && install -m 600 "$SRC$D/$f.example" "$D/$f"; done
    warn "translation relay: put your keys in $D/amont.txt and secours.json, then: sudo systemctl enable --now traduction-rotation"
  fi
fi
L="$SET/manifest/to-refill.txt"
if [ -f "$L" ] && grep -qv '^#' "$L"; then say "Passwords and keys to type in again"; grep -v '^#' "$L" | sed 's/^/   /'; fi
[ -z "$FAIL" ] || die "some files were not copied, see WARN above"
say "Step 50 done. Replaced files: $OLD"
