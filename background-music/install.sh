#!/bin/bash
# =============================================================================
# Background music for EmulationStation (RetroPie) - installer
#
#   bash install.sh            install or update
#   bash install.sh remove     take it out again
#
# Music plays in the system carousel and in the RetroPie menu only. Entering a
# game list fades it out and pauses it; coming back fades it in where it was.
# Plays the MP3 files of one folder (Side-A), shuffled, in a loop. Joypad:
# L2 previous track, R2 next track, L3 music on/off, R3 pause / resume.
#
# Folder and menu layout follow IMP (github.com/RapidEdwin08/imp), whose icons
# it uses; IMP itself is not needed. If IMP is installed, its player is turned off.
#
# Needs: RetroPie on Debian Trixie (Raspberry Pi OS 64-bit on Pi 5 or Pi 4, or x86-64).
# Run it as the RetroPie user (pi), from SSH, without sudo, EmulationStation closed.
# Menu language:    follows EmulationStation (UI settings > Language).
#                   BGM_LANG=fr|en bash install.sh forces one.
# Sound card:       BGM_CARD=2 bash install.sh      (default: found by itself)
# Sound output:     BGM_DEVICE=<n>, BGM_AUDIO=alsa|system  (see bgm-asound.sh)
# =============================================================================
set -uo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
LANG_BGM="${BGM_LANG:-}"
IMP=/opt/retropie/configs/imp
B="$IMP/bgm"
ALL=/opt/retropie/configs/all
ESD="$ALL/emulationstation"
EV="$ESD/scripts"
MENU="$HOME/RetroPie/retropiemenu"
I="$MENU/imp"
A="$I/music/bgm/A-SIDE"
GL="$ESD/gamelists/retropie/gamelist.xml"
ICONS="https://raw.githubusercontent.com/RapidEdwin08/imp/a7c686c71fd5fa92810df91cd33557d069f67142/main-imp/icons/imp"
ES='emulationstation/emulationstation( |$)'

say()  { printf '\n== %s\n' "$*"; }
ok()   { printf '   OK    %s\n' "$*"; }
warn() { printf '   WARN  %s\n' "$*"; }
die()  { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -ne 0 ] || die "run it as the RetroPie user, without sudo"
[ -d "$ALL" ] && [ -d "$MENU" ] || die "RetroPie is not installed for this user"
[[ "$LANG_BGM" =~ ^(fr|en|)$ ]] || die "BGM_LANG must be fr or en"
sudo true || die "sudo is needed"
pgrep -f "$ES" >/dev/null && die "quit EmulationStation first (Start, Quit), it rewrites its menu lists when it closes"

# Installs only what is missing: nothing already there is upgraded or removed
need() {
  local p miss=()
  for p in "$@"; do [ "$(dpkg-query -W -f='${db:Status-Status}' "$p" 2>/dev/null)" = installed ] || miss+=("$p"); done
  [ ${#miss[@]} -eq 0 ] && return 0
  echo "   installing: ${miss[*]}"
  sudo apt-get update -q && sudo apt-get install -y -q --no-upgrade --no-remove "${miss[@]}"
}

MENU_SETUP="$SRC/../system/retropiemenu-setup.sh"   # RetroPie menu launcher, shared with wireless-display

autostart_line() { echo "pgrep -f bgm-boutons.py >/dev/null || setsid -f python3 $B/bgm-boutons.py >/dev/null 2>&1"; }

# ------------------------------------------------------------------- remove
if [ "${1:-}" = remove ]; then
  say "Removing the background music"
  [ -x "$B/bgm-ctl.sh" ] && "$B/bgm-ctl.sh" stop
  pkill -f bgm-boutons.py
  rm -f "$EV"/{system-select,game-select,game-start,game-end,quit}/bgm.sh
  [ -f "$ALL/autostart.sh" ] && sed -i '/bgm-boutons\.py/d' "$ALL/autostart.sh"
  rm -f "$I/Musique on-off.sh" "$I/Pause - Reprise.sh" "$I/Piece precedente.sh" "$I/Piece suivante.sh"
  rm -rf "$I/Fondu"; rm -f "$I"/Volume/Volume\ *.sh
  [ -f "$GL" ] && python3 - "$GL" <<'PY'
import sys, xml.etree.ElementTree as ET
t = ET.parse(sys.argv[1]); r = t.getroot()
for e in list(r):
    p = e.findtext('path') or ''
    if p.startswith('./imp/'): r.remove(e)
ET.indent(t, '\t'); t.write(sys.argv[1], encoding='utf-8', xml_declaration=True)
PY
  rm -rf "$B"
  [ -f "$MENU_SETUP" ] && bash "$MENU_SETUP" remove
  ok "removed. Your MP3 files are still in $A"
  echo "   Still in place, harmless: the shared sound output (dmix) and the BGM device in ~/.asoundrc*"
  exit 0
fi
[ -z "${1:-}" ] || die "usage: bash install.sh [remove]"
for f in bgm-ctl.sh bgm-player.sh bgm-boutons.py bgm-asound.sh bgm-lang.sh gamelist-bgm.py imp.png; do
  [ -f "$SRC/$f" ] || die "$f is missing next to install.sh"; done
[ -f "$MENU_SETUP" ] || die "system/retropiemenu-setup.sh is missing: clone the whole repository"

# ------------------------------------------------------------------- system
say "Packages"
need mpg123 alsa-utils python3 dialog curl util-linux || die "apt failed, nothing was changed"
ok "mpg123 $(mpg123 --version 2>/dev/null | awk '{print $2}')"

# -------------------------------------------------------------------- sound
say "Sound"
[ -x "$B/bgm-ctl.sh" ] && "$B/bgm-ctl.sh" stop >/dev/null 2>&1   # an earlier version may still be playing
pkill -f 'mpg123 (-o alsa )?-R -a bgm' 2>/dev/null
mkdir -p "$B" 2>/dev/null || { sudo mkdir -p "$B" && sudo chown "$(id -u):$(id -g)" "$IMP" "$B"; } || die "cannot create $B"
for f in bgm-ctl.sh bgm-player.sh bgm-asound.sh; do install -m 755 "$SRC/$f" "$B/$f"; done
for f in bgm-boutons.py gamelist-bgm.py; do install -m 755 "$SRC/$f" "$B/$f"; done
install -m 644 "$SRC/bgm-lang.sh" "$B/bgm-lang.sh"
if [ -n "$LANG_BGM" ]; then echo "$LANG_BGM" > "$B/langue"; else rm -f "$B/langue"; fi
bash "$B/bgm-asound.sh" ${BGM_CARD:+"$BGM_CARD"} || die "could not set up the sound (aplay -l, then BGM_CARD=<n>)"

# ----------------------------------------------------------------- settings
[ -f "$B/volume" ] || echo 50 > "$B/volume"
[ -f "$B/fondu" ] || echo 20 > "$B/fondu"
if [ ! -f "$B/boutons.cfg" ] && [ -f "$SRC/boutons-teensy.cfg" ] && grep -qs 'Teensyduino' /proc/bus/input/devices; then
  cp "$SRC/boutons-teensy.cfg" "$B/boutons.cfg"; ok "joypad buttons: Teensy LC of the handheld"
else ok "joypad buttons: $( [ -f "$B/boutons.cfg" ] && echo "$B/boutons.cfg" || echo "from es_input.cfg or the RetroArch joypad file")"; fi
mkdir -p "$A"
ok "music folder: $A ($(find "$A" -maxdepth 1 -iname '*.mp3' | wc -l) MP3 files)"

# ------------------------------------------------------------- EmulationStation
say "EmulationStation"
for e in system-select game-select game-start game-end quit; do mkdir -p "$EV/$e"; done
# The last view is kept in /dev/shm/bgm.vue so that each key press does not restart a fade.
# "play" is trusted only while the player runs: after EmulationStation was closed without
# its menu, or mpg123 was killed, the next view starts the music again.
cat > "$EV/system-select/bgm.sh" <<'EOS'
#!/bin/sh
v=; [ -f /dev/shm/bgm.vue ] && read -r v < /dev/shm/bgm.vue
if [ "$v" = play ] && [ -p /dev/shm/bgm.fifo ] && kill -0 "$(cat /dev/shm/bgm.pid 2>/dev/null)" 2>/dev/null; then exit 0; fi
echo play > /dev/shm/bgm.vue
setsid -f /opt/retropie/configs/imp/bgm/bgm-ctl.sh play </dev/null >/dev/null 2>&1
exit 0
EOS
cat > "$EV/game-select/bgm.sh" <<'EOS'
#!/bin/sh
if [ "$1" = retropie ]; then w=play; else w=pause; fi
v=; [ -f /dev/shm/bgm.vue ] && read -r v < /dev/shm/bgm.vue
if [ "$v" = "$w" ]; then
  [ "$w" = pause ] && exit 0
  [ -p /dev/shm/bgm.fifo ] && kill -0 "$(cat /dev/shm/bgm.pid 2>/dev/null)" 2>/dev/null && exit 0
fi
echo $w > /dev/shm/bgm.vue
setsid -f /opt/retropie/configs/imp/bgm/bgm-ctl.sh $w </dev/null >/dev/null 2>&1
exit 0
EOS
printf '#!/bin/sh\n%s/bgm-ctl.sh jeu "$1" </dev/null >/dev/null 2>&1\nexit 0\n' "$B" > "$EV/game-start/bgm.sh"
printf '#!/bin/sh\nsetsid -f %s/bgm-ctl.sh retour </dev/null >/dev/null 2>&1\nexit 0\n' "$B" > "$EV/game-end/bgm.sh"
printf '#!/bin/sh\nrm -f /dev/shm/bgm.vue\n%s/bgm-ctl.sh stop </dev/null >/dev/null 2>&1\nexit 0\n' "$B" > "$EV/quit/bgm.sh"
chmod 755 "$EV"/*/bgm.sh
ok "event scripts in $EV"

bash "$MENU_SETUP" --bgm || warn "RetroPie menu launcher not installed"

# --------------------------------------------------------------------- menu
say "Menu: Background Music (${LANG_BGM:-language of EmulationStation})"
if [ -d "$IMP/settings" ]; then        # IMP is installed: its player and menu entries are put aside
  mkdir -p "$I/.imp-original"
  for f in "$I"/*.sh "$I/Settings" "$I/Volume"; do
    [ -e "$f" ] || continue
    case "$(basename "$f")" in "Musique on-off.sh"|"Pause - Reprise.sh"|"Piece precedente.sh"|"Piece suivante.sh") continue;; esac
    [ "$(basename "$f")" = Volume ] && ! ls "$f" | grep -q '^\[' && continue
    mv "$f" "$I/.imp-original/" 2>/dev/null
  done
  for s in music-startup startupsong music-switch; do echo 0 > "$IMP/settings/$s.flag"; done
  for f in "$ALL/runcommand-onstart.sh" "$ALL/runcommand-onend.sh"; do
    [ -f "$f" ] && sed -i 's|^bash /opt/retropie/configs/imp/run-on|#&|' "$f"; done
  [ -f "$ALL/autostart.sh" ] && sed -i '/configs\/imp\/boot\.sh/d' "$ALL/autostart.sh"
  sed -i '/configs\/imp\/run-onbashrc\.sh/d' "$HOME/.bashrc"
  F=scriptmodules/supplementary/autostart.sh
  if [ -d "$HOME/RetroPie-Setup/.git" ] && git -C "$HOME/RetroPie-Setup" diff --quiet -- "$F" 2>/dev/null; then :
  elif [ -d "$HOME/RetroPie-Setup/.git" ] && ! git -C "$HOME/RetroPie-Setup" diff -U0 -- "$F" | grep '^[-+][^-+]' | grep -qv 'emulationstation #auto'; then
    git -C "$HOME/RetroPie-Setup" checkout -- "$F" && ok "RetroPie-Setup: IMP change to $F undone"
  fi
  ok "IMP found: its player is off, its old menu entries are in $I/.imp-original"
fi
mkdir -p "$I/Volume" "$I/Fondu" "$MENU/icons"
C="$B/bgm-ctl.sh"
# box texts are chosen when the entry runs, in the language of EmulationStation (bgm-lang.sh)
LT=". $B/bgm-lang.sh"
box() { printf '%s; dialog --infobox "\\n  %s" 5 34; sleep 1\n' "$LT" "$1"; }
cat > "$I/Musique on-off.sh" <<EOS
#!/bin/bash
$LT
r=\$($C onoff)
if [ "\$r" = on ]; then t="\$T_ON"; else t="\$T_OFF"; fi
dialog --infobox "\\n  \$t" 5 34; sleep 1
EOS
cat > "$I/Pause - Reprise.sh" <<EOS
#!/bin/bash
$LT
$C pauseman
if [ -f /dev/shm/bgm.manuel ]; then t="\$T_P"; else t="\$T_R"; fi
dialog --infobox "\\n  \$t" 5 34; sleep 1
EOS
printf '#!/bin/bash\n%s precedente\n' "$C" > "$I/Piece precedente.sh"
printf '#!/bin/bash\n%s suivante\n' "$C" > "$I/Piece suivante.sh"
for v in 10 20 30 40 50 60 70 80 90 100; do
  { printf '#!/bin/bash\n%s volume %s\n' "$C" "$v"; box "\$(printf \"\$T_V\" $v)"; } > "$I/Volume/Volume $v.sh"
done
for d in 0 10 20 40; do
  if [ $d = 0 ]; then t='$T_F0'; else t="\$(printf \"\$T_F\" $((d / 10)))"; fi
  { printf '#!/bin/bash\n%s fondu %s\n' "$C" "$d"; box "$t"; } > "$I/Fondu/Fondu $d.sh"
done
chmod 755 "$I"/*.sh "$I"/Volume/*.sh "$I"/Fondu/*.sh
for f in "$I"/*.sh "$I"/Volume/*.sh "$I"/Fondu/*.sh; do bash -n "$f" || die "syntax error in $f"; done
ok "menu entries in $I"

install -m 644 "$SRC/imp.png" "$MENU/icons/imp.png"
MISS=0
for n in impsettingmusicon imppause impprevious impnext impvolume impsettingfadeon impsettingfadeoff \
         impsettingfadeon5 impsettingfadeon10 impvolume{10,20,30,40,50,60,70,80,90,100}; do
  [ -s "$MENU/icons/$n.png" ] && continue
  curl -fsSL "$ICONS/$n.png" -o "$MENU/icons/$n.png" 2>/dev/null || { rm -f "$MENU/icons/$n.png"; MISS=$((MISS + 1)); }
done
[ $MISS = 0 ] && ok "icons in $MENU/icons" || warn "$MISS icons could not be downloaded (no Internet?): the entries show no picture"

for G in "$GL" "$MENU/gamelist.xml"; do
  if [ -f "$G" ]; then [ -f "$G.before-background-music" ] || cp -p "$G" "$G.before-background-music"
  elif [ "$G" = "$GL" ]; then mkdir -p "$(dirname "$G")"; printf '<?xml version="1.0"?>\n<gameList>\n</gameList>\n' > "$G"
  else continue; fi
  # names in English: EmulationStation translates them (lang/*.ini); BGM_LANG=fr writes them in French
  python3 "$B/gamelist-bgm.py" --lang "${LANG_BGM:-en}" "$G" || warn "could not write $G"
done

# ------------------------------------------------------------------- buttons
say "Joypad buttons"
if ! ls /dev/input/js* >/dev/null 2>&1 && sudo modprobe joydev 2>/dev/null; then
  echo joydev | sudo tee /etc/modules-load.d/joydev.conf >/dev/null; ok "joydev module loaded (also at boot)"; fi
touch "$ALL/autostart.sh"; sed -i '/bgm-boutons\.py/d' "$ALL/autostart.sh"
if grep -q '^emulationstation' "$ALL/autostart.sh"; then sed -i "/^emulationstation/i $(autostart_line)" "$ALL/autostart.sh"
else { autostart_line; cat "$ALL/autostart.sh"; } > /tmp/bgm.$$ && cat /tmp/bgm.$$ > "$ALL/autostart.sh"; rm -f /tmp/bgm.$$; fi
bash -n "$ALL/autostart.sh" || warn "check $ALL/autostart.sh"
pkill -f bgm-boutons.py; setsid -f python3 "$B/bgm-boutons.py" >/dev/null 2>&1
timeout 2 python3 "$B/bgm-boutons.py" --test </dev/null 2>/dev/null | head -2 | sed 's/^/   /'
ok "started with EmulationStation (autostart.sh)"

say "Done"
echo "   Copy MP3 files into $A"
echo "   Then start EmulationStation: the music starts in the system carousel."
echo "   RetroPie menu, Background Music: music on/off, pause, tracks, volume, fade."
