#!/bin/bash
# =============================================================================
# Wireless display for RetroPie - installer
#
#   bash install.sh            install or update
#   bash install.sh remove     take everything out again
#
# Adds "Wireless display" to the RetroPie menu. The console is shown on any TV,
# phone, tablet or computer that runs Moonlight. Nothing runs while it is off.
#
# Needs: RetroPie on 64-bit Raspberry Pi OS / Debian Trixie. Made on a Pi 5.
# Run it as the RetroPie user (pi), from SSH or a terminal, without sudo.
# Choose another Sunshine version with:  SUNSHINE_TAG=latest bash install.sh
# =============================================================================
set -uo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
TAG="${SUNSHINE_TAG:-v2026.914.233613}"                # version tested on the console
REPOS="${SUNSHINE_REPO:-SunshineStream/Sunshine LizardByte/Sunshine}"
DIR=/opt/retropie/supplementary/wireless-display
ALL=/opt/retropie/configs/all
CONF="$ALL/wireless-display.conf"
MENU="$HOME/RetroPie/retropiemenu"
GL="$HOME/.emulationstation/gamelists/retropie/gamelist.xml"
CMD=/boot/firmware/cmdline.txt
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

say()  { printf '\n== %s\n' "$*"; }
ok()   { printf '   OK    %s\n' "$*"; }
warn() { printf '   WARN  %s\n' "$*"; }
die()  { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }
ask()  { local a; [ -t 0 ] || return 0; read -rp "   $1 [Y/n] " a; [[ ! "$a" =~ ^[Nn] ]]; }

[ "$(id -u)" -ne 0 ] || die "run it as the RetroPie user, without sudo"
[ -d "$ALL" ] && [ -d "$MENU" ] || die "RetroPie is not installed for this user"
sudo true || die "sudo is needed"

# Installs only what is missing: nothing already there is upgraded or removed
need() {           # need [-t release] package...
  local t=() p miss=(); [ "$1" = -t ] && { t=(-t "$2"); shift 2; }
  for p in "$@"; do [ "$(dpkg-query -W -f='${db:Status-Status}' "$p" 2>/dev/null)" = installed ] || miss+=("$p"); done
  [ ${#miss[@]} -eq 0 ] && return 0
  echo "   installing: ${miss[*]}"
  [ -n "${UPDATED:-}" ] || { sudo apt-get update -q || return 1; UPDATED=1; }
  sudo apt-get install -y -q --no-upgrade --no-remove "${t[@]}" "${miss[@]}"
}

gamelist() {       # gamelist add|remove
  python3 - "$GL" "$1" "${2:-}" <<'PY'
import os, sys, xml.etree.ElementTree as ET
path, what, icon = sys.argv[1:4]
if os.path.isfile(path): root = ET.parse(path).getroot()
elif what == "add": root = ET.Element("gameList"); os.makedirs(os.path.dirname(path), exist_ok=True)
else: sys.exit(0)
for g in list(root.findall("game")):
    if os.path.basename((g.findtext("path") or "").replace(". ", "./")) in ("wireless-display.sh", "ecran-sans-fil.sh"): root.remove(g)
if what == "add":
    g = ET.SubElement(root, "game")
    for k, v in (("path", "./wireless-display.sh"), ("name", "Wireless display"),
                 ("desc", "Show the console on a TV, without a cable. Choose the console screen, the TV, or both."),
                 ("image", "./icons/" + icon)): ET.SubElement(g, k).text = v
ET.indent(root, "\t")
ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)
PY
}
unhook() {
  local f
  for f in "$ALL/runcommand-onstart.sh" "$ALL/runcommand-onend.sh"; do
    [ -f "$f" ] && sed -i '/>>> wireless-display/,/<<< wireless-display/d; />>> ecran-sans-fil/,/<<< ecran-sans-fil/d' "$f"
  done
  [ -f "$ALL/autostart.sh" ] && sed -i '/wireless-display\.sh _boot/d; /asoundrc\.alsa-direct/d' "$ALL/autostart.sh"
}

# ------------------------------------------------------------------- remove
if [ "${1:-}" = remove ]; then
  say "Removing Wireless display"
  [ -x "$DIR/wireless-display.sh" ] && "$DIR/wireless-display.sh" off; sleep 1
  unhook; gamelist remove
  rm -f "$MENU/wireless-display.sh" "$MENU/icons/wireless-display.png" "$HOME/.asoundrc.pipewire"
  if grep -qs '^MASKED=1' "$CONF"; then systemctl --user unmask pipewire.socket pipewire.service pipewire-pulse.socket pipewire-pulse.service wireplumber.service 2>/dev/null; fi
  sudo rm -rf "$DIR" /usr/local/sbin/wireless-display-root /etc/sudoers.d/wireless-display; rm -f "$CONF"
  [ -f "$SRC/../system/retropiemenu-setup.sh" ] && bash "$SRC/../system/retropiemenu-setup.sh" remove
  ok "removed. Restart EmulationStation to refresh the menu"
  echo "   Still installed: sunshine and PipeWire. To remove them: sudo apt remove sunshine pipewire-pulse pipewire-alsa"
  echo "   Still in $CMD, harmless: the video= setting of the second HDMI port"
  exit 0
fi
[ -z "${1:-}" ] || die "usage: bash install.sh [remove]"
for f in wireless-display.sh wireless-display-root wireless-display.png; do [ -f "$SRC/$f" ] || die "$f is missing next to install.sh"; done
[ "$(cat "/dev/shm/wireless-display.$(id -u)" 2>/dev/null)" = tv ] && die "the console is in TV only mode. Choose 'Console screen only' first"

# ------------------------------------------------------------------- system
. /etc/os-release; ARCH=$(dpkg --print-architecture)
say "System: ${PRETTY_NAME:-?}, $ARCH"
[ -r /proc/device-tree/model ] && ok "$(tr -d '\0' < /proc/device-tree/model)"
need curl dialog alsa-utils libcap2-bin python3 || die "apt failed, nothing was changed"
ok "tools present"

# -------------------------------------------------------------------- sound
say "Sound"
MASKED=0; grep -qs '^MASKED=1' "$CONF" && MASKED=1
if systemctl --user is-active -q pipewire.socket pipewire.service pulseaudio.socket pulseaudio.service 2>/dev/null; then
  AUDIO=system; ok "this system already uses a sound server, left as it is"
else
  AUDIO=ondemand
  # All PipeWire packages must come from the same place
  T=(); V=$(dpkg-query -W -f='${Version}' libpipewire-0.3-0t64 2>/dev/null || dpkg-query -W -f='${Version}' libpipewire-0.3-0 2>/dev/null)
  [[ "$V" == *bpo* ]] && T=(-t "$VERSION_CODENAME-backports")
  need "${T[@]}" pipewire pipewire-pulse pipewire-alsa wireplumber || die "PipeWire install failed"
  need pulseaudio-utils || die "apt failed"
  systemctl --user mask --now pipewire.socket pipewire.service pipewire-pulse.socket pipewire-pulse.service wireplumber.service >/dev/null 2>&1 && MASKED=1
  # ~/.asoundrc sometimes belongs to root
  [ -e "$HOME/.asoundrc" ] && [ ! -O "$HOME/.asoundrc" ] && sudo chown "$(id -u):$(id -g)" "$HOME/.asoundrc"
  if [ ! -f "$HOME/.asoundrc.alsa-direct" ] && [ -f "$HOME/.asoundrc" ] && ! grep -q pipewire "$HOME/.asoundrc"; then
    cp "$HOME/.asoundrc" "$HOME/.asoundrc.alsa-direct"; fi
  printf 'pcm.!default { type pipewire }\nctl.!default { type pipewire }\n' > "$HOME/.asoundrc.pipewire"
  # background music (../background-music): its "bgm" device must exist while streaming too
  [ -f /opt/retropie/configs/imp/bgm/bgm-asound.sh ] && bash /opt/retropie/configs/imp/bgm/bgm-asound.sh >/dev/null
  ok "PipeWire runs only while streaming"
fi

# ----------------------------------------------------------------- Sunshine
say "Sunshine"
if command -v sunshine >/dev/null && [ -z "${SUNSHINE_TAG:-}" ]; then ok "already installed: $(dpkg-query -W -f='${Version}' sunshine 2>/dev/null)"
else
  URL=
  for r in $REPOS; do
    [ "$TAG" = latest ] && api="https://api.github.com/repos/$r/releases/latest" || api="https://api.github.com/repos/$r/releases/tags/$TAG"
    URL=$(curl -fsSL "$api" 2>/dev/null | grep -o '"browser_download_url": *"[^"]*"' | cut -d'"' -f4 \
          | grep -iE "(${ID}[-_]?${VERSION_CODENAME}|${ID}[-_]?${VERSION_ID})[^/]*${ARCH}\.deb$" | grep -viE 'debug|dbg' | head -1)
    [ -n "$URL" ] && break
  done
  [ -n "$URL" ] || die "no Sunshine package for $ID $VERSION_CODENAME $ARCH in $TAG. See https://github.com/LizardByte/Sunshine/releases"
  echo "   $URL"; P=$(mktemp -d)/sunshine.deb
  curl -fL --progress-bar "$URL" -o "$P" && chmod 755 "$(dirname "$P")" && sudo apt-get install -y -q --no-remove "$P" || die "Sunshine install failed"
  rm -rf "$(dirname "$P")"
fi
systemctl --user disable --now sunshine.service app-dev.lizardbyte.app.Sunshine.service >/dev/null 2>&1
[[ " $(id -nG) " == *" input "* ]] || sudo usermod -aG input "$(id -un)"
S="$HOME/.config/sunshine"; mkdir -p "$S"; touch "$S/sunshine.conf"
while read -r k v; do grep -qE "^$k *=" "$S/sunshine.conf" || echo "$k = $v" >> "$S/sunshine.conf"; done <<'EOC'
capture kms
encoder software
sw_preset ultrafast
sw_tune zerolatency
min_threads 2
origin_web_ui_allowed lan
EOC
[ -f "$S/apps.json" ] || printf '{\n  "env": { "PATH": "$(PATH):$(HOME)/.local/bin" },\n  "apps": [ { "name": "Desktop", "image-path": "desktop.png" } ]\n}\n' > "$S/apps.json"
ok "settings in $S/sunshine.conf"

# ------------------------------------------------------------------- screen
say "Screens"
CONSOLE=; TV=
for c in /sys/class/drm/card*-HDMI-A-*; do
  [ -e "$c/status" ] || continue; n="HDMI-A-${c##*HDMI-A-}"
  if [ "$(cat "$c/status")" = connected ]; then [ -z "$CONSOLE" ] && CONSOLE=$n || CONSOLE=both; else TV=$n; fi
done
[ "$CONSOLE" = both ] && { CONSOLE=; TV=; }
REBOOT=
if [ -n "$CONSOLE" ] && [ -n "$TV" ] && [ -f "$CMD" ]; then
  SIZE=$(tr ',' 'x' < /sys/class/graphics/fb0/virtual_size 2>/dev/null); SIZE="${SIZE:-1280x720}"
  ok "console screen on $CONSOLE ($SIZE), free port $TV"
  if grep -q "video=$TV:" "$CMD"; then ok "TV only mode is ready"
  elif ask "Add the 'TV only' mode (console screen off)? It adds video=$TV:${SIZE}M@60 to $CMD"; then
    [ -f "$CMD.before-wireless-display" ] || sudo cp -p "$CMD" "$CMD.before-wireless-display"
    sudo sed -i "1s/ *\$/ video=$TV:${SIZE}M@60/" "$CMD"; REBOOT=1; ok "added, needs a restart"
  else TV=; fi
else CONSOLE=; TV=; warn "'TV only' needs one HDMI screen and one free HDMI port: that mode is left out of the menu"; fi

# ------------------------------------------------------------ console files
say "Menu entry"
OLD="$HOME/wireless-display-old-$(date +%Y%m%d-%H%M%S)"
for f in "$MENU/ecran-sans-fil.sh" "$S/bascule-es.sh" "$S/relance-sunshine.sh"; do [ -f "$f" ] && mkdir -p "$OLD" && mv "$f" "$OLD/"; done
for f in "$ALL/autostart.sh" "$ALL/runcommand-onstart.sh" "$ALL/runcommand-onend.sh" "$GL"; do [ -f "$f" ] && mkdir -p "$OLD" && cp -p "$f" "$OLD/"; done
sudo install -D -m 755 "$SRC/wireless-display.sh" "$DIR/wireless-display.sh"
sudo install -m 755 -o root -g root "$SRC/wireless-display-root" /usr/local/sbin/wireless-display-root
TMP=$(mktemp); echo "$(id -un) ALL=(root) NOPASSWD: /usr/local/sbin/wireless-display-root" > "$TMP"
sudo visudo -cqf "$TMP" && sudo install -m 440 -o root -g root "$TMP" /etc/sudoers.d/wireless-display || die "sudoers check failed"
rm -f "$TMP"
printf '# Written by the Wireless display installer\nAUDIO=%s\nMASKED=%s\nCONSOLE=%s\nTV=%s\n' "$AUDIO" "$MASKED" "$CONSOLE" "$TV" > "$CONF"
mkdir -p "$MENU/icons"; printf '#!/bin/bash\nexec bash %s/wireless-display.sh\n' "$DIR" > "$MENU/wireless-display.sh"; chmod 755 "$MENU/wireless-display.sh"
ICON=wireless-display.png; install -m 644 "$SRC/$ICON" "$MENU/icons/$ICON"
[ -f "$GL" ] && I=$(sed -n '/sans-fil\|wireless-display/,/<\/game>/s/.*<image>\.\/icons\/\(.*\)<\/image>.*/\1/p' "$GL" | head -1) || I=
[ -n "$I" ] && [ -f "$MENU/icons/$I" ] && ICON=$I            # keeps an icon chosen before
gamelist add "$ICON" && ok "RetroPie menu: Wireless display ($ICON)"
# menus started without sudo, so quick arrow keys from the joypad reach the menu whole
if [ -f "$SRC/../system/retropiemenu-setup.sh" ]; then bash "$SRC/../system/retropiemenu-setup.sh" || warn "RetroPie menu launcher not installed"
else warn "system/retropiemenu-setup.sh not found: clone the whole repository so the menu works well with a joypad"; fi

unhook
touch "$ALL/autostart.sh" "$ALL/runcommand-onstart.sh"
{ echo "[ -f $DIR/wireless-display.sh ] && bash $DIR/wireless-display.sh _boot"; cat "$ALL/autostart.sh"; } > /tmp/wd.$$ && cat /tmp/wd.$$ > "$ALL/autostart.sh"; rm -f /tmp/wd.$$
[ -s "$ALL/runcommand-onstart.sh" ] && sed -i -e '$a\' "$ALL/runcommand-onstart.sh"
cat >> "$ALL/runcommand-onstart.sh" <<EOB
# >>> wireless-display (only acts while streaming)
[ -f "/dev/shm/wireless-display.\$(id -u)" ] && [ -f $DIR/wireless-display.sh ] && setsid nohup bash $DIR/wireless-display.sh _onstart >/dev/null 2>&1 </dev/null &
# <<< wireless-display
EOB
bash -n "$ALL/autostart.sh" && bash -n "$ALL/runcommand-onstart.sh" || warn "check $ALL/autostart.sh and runcommand-onstart.sh, the copies are in $OLD"
ok "previous versions of the changed files: $OLD"

# -------------------------------------------------------------------- Wi-Fi
if systemctl is-active -q NetworkManager; then
  printf '[connection]\nwifi.powersave = 2\n' | sudo tee /etc/NetworkManager/conf.d/99-wifi-powersave-off.conf >/dev/null
  ok "Wi-Fi power saving off after the next restart (it cuts the stream)"
fi

say "Done"
[ -n "$REBOOT" ] && echo "   Restart the console now: sudo reboot" || echo "   Restart EmulationStation to see the new menu entry."
echo "   Then: RetroPie menu, Wireless display. Pairing a TV: see README.md"
echo "   The first time you open the Sunshine web page, it asks you to create its login. This installer never asks for it."
