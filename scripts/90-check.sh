#!/bin/bash
# Compares the machine with what this repository expects. Changes nothing.
. "$(dirname "$0")/lib.sh"
t() { if eval "$2" >/dev/null 2>&1; then ok "$1"; else warn "$1${3:+  ->  $3}"; fi; }
say "Boot and graphics"
t "power and heat: $(vcgencmd get_throttled 2>/dev/null)" '[ "$(vcgencmd get_throttled)" = throttled=0x0 ]' "weak supply or heat"
t "HDMI0 forced to 800x480" 'grep -q video=HDMI-A-1:800x480 /proc/cmdline' "step 10, then reboot"
t "Mesa $(dpkg-query -W -f='${Version}' mesa-vulkan-drivers 2>/dev/null)" 'dpkg-query -W -f="\${Version}" mesa-vulkan-drivers | grep -q bpo13' "not from backports, step 10"
t "Vulkan on the Pi GPU" 'vulkaninfo --summary 2>/dev/null | grep -qi v3dv' "vulkaninfo --summary"
say "Hardware"
t "GPIO12 is PWM" 'pinctrl get 12 | grep -q PWM0_CHAN0' "step 10, then reboot"
t "fan.service" 'systemctl is-active fan.service' "journalctl -u fan.service"
t "tpa2016.service" 'systemctl is-active tpa2016.service' "journalctl -u tpa2016.service"
t "amplifier: AGC off" '[ "$(sudo i2cget -y 1 0x58 7)" = 0xc0 ]' "switch SW 01 on? wiring?"
t "USB audio adapter" 'dac_card' "lsusb"
t "Teensy LC" 'grep -q Teensy /proc/bus/input/devices' "flash the firmware"
say "RetroPie"
t "EmulationStation" 'command -v emulationstation' "step 30"
t "theme" "[ -d /etc/emulationstation/themes/$(basename "$THEME_REPO") ]" "step 30"
L="$SET/manifest/retropie-packages.tsv"
if [ -f "$L" ]; then
  N=0; while IFS=$'\t' read -r k id _; do case "$k" in ''|'#'*) continue;; esac; [ -d "/opt/retropie/$k/$id" ] || { warn "package missing: $id"; N=$((N+1)); }; done < "$L"
  [ $N = 0 ] && ok "every saved package is installed"
else warn "no saved package list: run backup.py on the console"; fi
say "Wireless display"
t "Sunshine" 'command -v sunshine' "step 60"
t "screen capture right" 'getcap "$(readlink -f "$(command -v sunshine)")" | grep -q cap_sys_admin' "step 60"
t "menu entry" '[ -f /home/pi/RetroPie/retropiemenu/wireless-display.sh ]' "step 60"
