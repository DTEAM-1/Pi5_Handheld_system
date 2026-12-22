#!/bin/bash
# Launcher for the RetroPie menu entries (system "retropie" in es_systems.cfg):
#   <command>bash /opt/retropie/configs/all/retropiemenu.sh %ROM%</command>
#
# - Background Music entries (imp/...): run directly, they need no joypad.
# - Menus in DIRECT: joy2key + bash as this user, like runcommand does. Through
#   "sudo retropie_packages.sh" (sudo with use_pty on Debian Trixie), arrow keys
#   sent quickly can reach dialog cut in two: it sees a lone Esc and closes.
# - Everything else: the stock RetroPie way.
f="$1"
menu="$HOME/RetroPie/retropiemenu"
joy=/opt/retropie/admin/joy2key/joy2key
DIRECT="wireless-display.sh bluetooth-headphones.sh"

direct() {
  sudo "$joy" stop >/dev/null 2>&1
  "$joy" start >/dev/null 2>&1 &
  bash "$f"
  sudo "$joy" stop >/dev/null 2>&1
}

case "$f" in
  "$menu"/imp/*.sh) bash "$f" ;;
  *.sh) for d in $DIRECT; do [[ "$f" == */"$d" ]] && { direct; clear; exit 0; }; done
        if [[ "$f" == "$menu"/* ]]; then sudo "$HOME/RetroPie-Setup/retropie_packages.sh" retropiemenu launch "$f"
        else bash "$f"; fi ;;
  *) sudo "$HOME/RetroPie-Setup/retropie_packages.sh" retropiemenu launch "$f" ;;
esac
clear
exit 0
