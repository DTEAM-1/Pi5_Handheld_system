#!/bin/bash
# =============================================================================
# Bluetooth headphones for RetroPie - installer
#
#   bash install.sh            install or update
#   bash install.sh remove     take everything out again
#
# Adds "Bluetooth headphones" to the RetroPie menu. Nothing runs while it is off.
# The sound goes back to the console when EmulationStation is quit and at every start.
# Run it as the RetroPie user (pi), without sudo.
# =============================================================================
set -uo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
N=bluetooth-headphones
DIR=/opt/retropie/supplementary/bluetooth-headphones
ALL=/opt/retropie/configs/all
CONF="$ALL/$N.conf"
ESCFG="$ALL/emulationstation"
MENU="${HOME:?}/RetroPie/retropiemenu"
GL="$HOME/.emulationstation/gamelists/retropie/gamelist.xml"
LAUNCH="$ALL/retropiemenu.sh"
WD=/opt/retropie/supplementary/wireless-display/wireless-display.sh
DESC="Send the sound of the console to Bluetooth headphones. Search, connect, or go back to the speakers."
DESC_FR="Envoie le son de la console dans des écouteurs Bluetooth. Rechercher, connecter ou revenir aux haut-parleurs."

say()  { printf '\n== %s\n' "$*"; }
ok()   { printf '   OK    %s\n' "$*"; }
warn() { printf '   WARN  %s\n' "$*"; }
die()  { printf '\nARRETE : %s\n' "$*" >&2; exit 1; }
inst() { [ "$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null)" = installed ]; }

[ "$(id -u)" -ne 0 ] || die "run it as the RetroPie user, without sudo"
[ -d "$ALL" ] && [ -d "$MENU" ] || die "RetroPie is not installed for this user"

gamelist() {       # gamelist add|remove
  python3 - "$GL" "$1" "$DESC" <<'PY'
import os, sys, xml.etree.ElementTree as ET
path, what, desc = sys.argv[1:4]
if os.path.isfile(path): root = ET.parse(path).getroot()
elif what == "add": root = ET.Element("gameList"); os.makedirs(os.path.dirname(path), exist_ok=True)
else: sys.exit(0)
for g in list(root.findall("game")):
    if os.path.basename(g.findtext("path") or "") == "bluetooth-headphones.sh": root.remove(g)
if what == "add":
    g = ET.SubElement(root, "game")
    for k, v in (("path", "./bluetooth-headphones.sh"), ("name", "Bluetooth headphones"), ("desc", desc),
                 ("image", "./icons/bluetooth-headphones.png")): ET.SubElement(g, k).text = v
ET.indent(root, "\t")
ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)
PY
}
unhook() {
  [ -f "$ALL/autostart.sh" ] && sed -i "/$N\.sh _boot/d" "$ALL/autostart.sh"
  rm -f /opt/retropie/configs/all/emulationstation/scripts/quit/bluetooth-headphones.sh
}
# the Wireless display script, wherever this console has it
wd_copies() { local f; for f in "$WD" "$MENU/wireless-display.sh"; do [ -f "$f" ] && grep -q '^set_mode()' "$f" && echo "$f"; done; }

if [ "${1:-}" = remove ]; then
  say "Removing Bluetooth headphones"
  [ -f "$DIR/$N.sh" ] && bash "$DIR/$N.sh" off
  unhook; gamelist remove
  [ -f "$LAUNCH" ] && sed -i "s/ $N\.sh//" "$LAUNCH"
  for f in $(wd_copies); do sudo sed -i "/# $N\$/d" "$f"; done
  [ -f "$ESCFG/lang/fr.ini" ] && sed -i '/^Bluetooth headphones=/d; /^Send the sound of the console to Bluetooth headphones\./d' "$ESCFG/lang/fr.ini"
  rm -f "${HOME:?}/RetroPie/retropiemenu/bluetooth-headphones.sh" "${HOME:?}/RetroPie/retropiemenu/icons/bluetooth-headphones.png"
  rm -f /opt/retropie/configs/all/bluetooth-headphones.conf
  sudo rm -f /opt/retropie/supplementary/bluetooth-headphones/bluetooth-headphones.sh
  sudo rmdir /opt/retropie/supplementary/bluetooth-headphones 2>/dev/null
  [ -f "$SRC/../system/retropiemenu-setup.sh" ] && bash "$SRC/../system/retropiemenu-setup.sh" remove
  ok "removed. Restart EmulationStation. Bluetooth, PipeWire and the paired devices stay"
  exit 0
fi
[ -z "${1:-}" ] || die "usage: bash install.sh [remove]"
for f in $N.sh $N.png; do [ -f "$SRC/$f" ] || die "$f is missing next to install.sh"; done
bash -n "$SRC/$N.sh" || die "$N.sh is damaged"

say "Packages"
V=$(dpkg-query -W -f='${Version}' pipewire 2>/dev/null); T=()
[[ "$V" == *bpo* ]] && { . /etc/os-release; T=(-t "$VERSION_CODENAME-backports"); }
miss=(); for p in pipewire pipewire-pulse pipewire-alsa wireplumber libspa-0.2-bluetooth pulseaudio-utils; do inst $p || miss+=($p); done
base=(); for p in bluez dialog alsa-utils python3; do inst $p || base+=($p); done
if [ ${#miss[@]} -gt 0 ] || [ ${#base[@]} -gt 0 ]; then
  sudo apt-get update -q </dev/null || die "apt update"
  [ ${#base[@]} -eq 0 ] || sudo apt-get install -y -q --no-upgrade --no-remove "${base[@]}" </dev/null || die "apt failed"
  [ ${#miss[@]} -eq 0 ] || sudo apt-get install -y -q --no-upgrade --no-remove "${T[@]}" "${miss[@]}" </dev/null || die "apt failed"
fi
ok "all present"

say "Sound"
AUDIO=ondemand
if systemctl --user is-active -q pipewire.socket pipewire.service 2>/dev/null; then
  AUDIO=system; ok "PipeWire is always on here: only the output changes"
else
  systemctl --user mask pipewire.socket pipewire.service pipewire-pulse.socket pipewire-pulse.service wireplumber.service >/dev/null 2>&1
  [ -e "$HOME/.asoundrc" ] && [ ! -O "$HOME/.asoundrc" ] && sudo chown "$(id -u):$(id -g)" "$HOME/.asoundrc"
  if [ ! -f "$HOME/.asoundrc.alsa-direct" ] && [ -f "$HOME/.asoundrc" ] && ! grep -q 'type pipewire' "$HOME/.asoundrc"; then
    cp "$HOME/.asoundrc" "$HOME/.asoundrc.alsa-direct"; fi
  if [ ! -f "$HOME/.asoundrc.pipewire" ]; then
    printf 'pcm.!default { type pipewire }\nctl.!default { type pipewire }\n' > "$HOME/.asoundrc.pipewire"
    [ -f /opt/retropie/configs/imp/bgm/bgm-asound.sh ] && bash /opt/retropie/configs/imp/bgm/bgm-asound.sh >/dev/null
  fi
  ok "PipeWire runs only while headphones are used"
fi

say "Menu entry"
OLD="$HOME/$N-old-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$OLD"
for f in "$ALL/autostart.sh" "$LAUNCH" "$GL" "$ESCFG/lang/fr.ini" $(wd_copies); do [ -f "$f" ] && cp -p "$f" "$OLD/"; done
sudo install -D -m 755 "$SRC/$N.sh" "$DIR/$N.sh" || die "copy failed"
touch "$CONF"; sed -i '/^AUDIO=/d' "$CONF"; echo "AUDIO=$AUDIO" >> "$CONF"
mkdir -p "$MENU/icons"; install -m 644 "$SRC/$N.png" "$MENU/icons/$N.png"
printf '#!/bin/bash\nexec bash %s/%s.sh\n' "$DIR" "$N" > "$MENU/$N.sh"; chmod 755 "$MENU/$N.sh"
gamelist add && ok "RetroPie menu: Bluetooth headphones" || die "gamelist.xml not changed"
F="$ESCFG/lang/fr.ini"
if [ -f "$F" ]; then
  sed -i -e '$a\' "$F"
  grep -q '^Bluetooth headphones=' "$F" || printf 'Bluetooth headphones=Écouteurs Bluetooth\n%s=%s\n' "$DESC" "$DESC_FR" >> "$F"
  ok "French texts"
fi

# opened with joy2key and without sudo, like Wireless display: arrow keys reach the menu whole
SETUP="$SRC/../system/retropiemenu-setup.sh"
[ ! -f "$LAUNCH" ] && [ -f "$SETUP" ] && bash "$SETUP"
if [ -f "$LAUNCH" ] && ! grep -q "$N\.sh" "$LAUNCH"; then
  if grep -q '^DIRECT="' "$LAUNCH"; then sed -i "s/^DIRECT=\"\([^\"]*\)\"/DIRECT=\"\1 $N.sh\"/" "$LAUNCH"
  else sed -i "s/wireless-display\.sh; do/wireless-display.sh $N.sh; do/" "$LAUNCH"; fi
fi
if grep -qs "$N\.sh" "$LAUNCH" && bash -n "$LAUNCH"; then ok "menu opens without sudo (joypad arrows)"
else warn "launcher $LAUNCH not adapted: the arrows of the joypad may close the menu"; fi

say "Back to the console sound"
unhook; touch "$ALL/autostart.sh"
NEW="$(echo "[ -f $DIR/$N.sh ] && bash $DIR/$N.sh _boot"; cat "$ALL/autostart.sh")"
printf '%s\n' "$NEW" > "$ALL/autostart.sh"
bash -n "$ALL/autostart.sh" && ok "at every start" || warn "check $ALL/autostart.sh, copy in $OLD"
mkdir -p "$ESCFG/scripts/quit"
printf '#!/bin/sh\nbash %s/%s.sh off </dev/null >/dev/null 2>&1\nexit 0\n' "$DIR" "$N" > "$ESCFG/scripts/quit/$N.sh"
chmod 755 "$ESCFG/scripts/quit/$N.sh"; ok "when EmulationStation is quit or restarted, or the console shut down"
for f in $(wd_copies); do
  grep -q "# $N\$" "$f" || sudo sed -i "/^set_mode()/a\\  [ -e \"/dev/shm/$N.\$(id -u)\" ] \&\& bash $DIR/$N.sh off >/dev/null 2>\&1  # $N" "$f"
  bash -n "$f" && ok "when Wireless display is used" || warn "check $f, copy in $OLD"
done

say "Done"
echo "   Copies of the changed files: $OLD"
echo "   Restart EmulationStation to see the new entry."
