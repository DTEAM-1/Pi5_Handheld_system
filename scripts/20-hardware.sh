#!/bin/bash
# Fan on GPIO12, TPA2016 amplifier, USB audio adapter
. "$(dirname "$0")/lib.sh"

say "Fan"
[ -d /sys/class/pwm/pwmchip0 ] || die "no pwmchip0: run step 10, then reboot"
install -m 755 "$REPO/system/fan.py" "$HOME_PI/fan.py"
sudo install -m 644 "$REPO/system/fan.service" /etc/systemd/system/fan.service

say "Amplifier"
sudo install -m 755 "$REPO/system/tpa2016-watch.sh" /usr/local/bin/tpa2016-watch.sh
sudo install -m 644 "$REPO/system/tpa2016.service" /etc/systemd/system/tpa2016.service
sudo systemctl daemon-reload
sudo systemctl enable fan.service tpa2016.service
sudo systemctl restart fan.service tpa2016.service
sleep 3
systemctl is-active --quiet fan.service && ok "fan.service runs" || warn "fan.service does not run: journalctl -u fan.service"
if sudo i2cget -y 1 0x58 7 >/dev/null 2>&1; then ok "amplifier found, register 7 = $(sudo i2cget -y 1 0x58 7) (0xc0 expected)"
else warn "amplifier not found at 0x58: check the slide switch SW 01, then pins 1, 2, 3, 5 and 14"; fi

say "Sound"
if N=$(dac_card); then
  ok "USB audio adapter is card $N"
  if [ ! -e "$HOME_PI/.asoundrc" ]; then
    printf 'defaults.pcm.card %s\ndefaults.ctl.card %s\n' "$N" "$N" > "$HOME_PI/.asoundrc"; ok "$HOME_PI/.asoundrc created"
  fi
  amixer -c "$N" scontrols | sed -n "s/^Simple mixer control '\(.*\)',\([0-9]*\)$/\1,\2/p" | grep -vi '^mic' \
    | while IFS= read -r c; do amixer -q -c "$N" sset "$c" 100% unmute 2>/dev/null || amixer -q -c "$N" sset "$c" 100% 2>/dev/null; done
  sudo alsactl store; ok "adapter volume at 100 %, the wheel does the rest"
else warn "USB audio adapter $DAC_USBID not found (lsusb)"; fi
if grep -qs 'Teensy' /proc/bus/input/devices; then ok "Teensy LC found"; else warn "no Teensy found: flash it first, see docs/HARDWARE.md"; fi
say "Step 20 done"
