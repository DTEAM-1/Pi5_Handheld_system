#!/bin/bash
# Rebuild the console, one step at a time.
#   ./install.sh          show the steps
#   ./install.sh next     run the next step
#   ./install.sh 50       run one step (again)
cd "$(dirname "$0")" || exit 1
STATE="$HOME/.pi5-handheld-steps"; touch "$STATE"
STEPS=(10-system 20-hardware 30-retropie 40-emulators 50-settings 60-wireless-display 70-background-music 75-bluetooth-headphones 80-carousel-videos 85-language 90-check)
TEXT=("System, Mesa from backports, boot settings, then REBOOT" "Fan, amplifier, sound" "RetroPie, extra modules, theme (hours)"
      "Every emulator the console had (hours)" "My settings" "Wireless display" "Background music"
      "Bluetooth headphones"
      "Game videos in the system carousel (about 15 min)"
      "EmulationStation in French (about 15 min)" "Check everything")
run() {
  echo "### $1"
  if bash "scripts/$1.sh"; then grep -qx "$1" "$STATE" || echo "$1" >> "$STATE"
  else echo; echo "Step $1 did not finish. Fix the message above, then run it again."; exit 1; fi
}
case "${1:-}" in
  next) for s in "${STEPS[@]}"; do grep -qx "$s" "$STATE" || { run "$s"; exit; }; done; echo "All steps are done.";;
  [0-9]*) for s in "${STEPS[@]}"; do [ "${s%%-*}" = "$1" ] && { run "$s"; exit; }; done; echo "No step $1"; exit 1;;
  "") for i in "${!STEPS[@]}"; do m=" "; grep -qx "${STEPS[$i]}" "$STATE" && m=x; printf '[%s] %s  %s\n' "$m" "${STEPS[$i]%%-*}" "${TEXT[$i]}"; done
      echo; echo "Next step: ./install.sh next";;
  *) sed -n '2,6p' "$0"; exit 1;;
esac
