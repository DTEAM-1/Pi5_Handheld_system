#!/bin/bash
# System packages, Mesa from trixie-backports, boot settings
. "$(dirname "$0")/lib.sh"
CFG=/boot/firmware/config.txt; CMD=/boot/firmware/cmdline.txt

say "Checking the machine"
[ "$(dpkg --print-architecture)" = arm64 ] || die "64-bit Raspberry Pi OS is needed"
. /etc/os-release; [ "${VERSION_CODENAME:-}" = trixie ] || die "this is ${VERSION_CODENAME:-unknown}, not Trixie"
MODEL=$(tr -d '\0' < /proc/device-tree/model)
case "$MODEL" in *"Raspberry Pi 5"*) ok "$MODEL, $PRETTY_NAME";; *) die "made for a Raspberry Pi 5, this is: $MODEL";; esac
[ -f "$CFG" ] && [ -f "$CMD" ] || die "$CFG or $CMD not found"

say "Updating the system"
sudo apt-get update && sudo apt-get -y full-upgrade || die "apt failed"
sudo apt-get install -y git curl rsync dialog unzip xmlstarlet i2c-tools alsa-utils \
  python3 python3-pil fonts-dejavu-core libcap2-bin vulkan-tools mesa-utils tmux || die "apt failed"

say "Adding trixie-backports"
if grep -rqs trixie-backports /etc/apt/sources.list /etc/apt/sources.list.d/; then ok "already there"
else
  KEY=$(grep -hs '^Signed-By:' /etc/apt/sources.list.d/debian.sources | awk '{print $2; exit}')
  [ -n "$KEY" ] || KEY=/usr/share/keyrings/debian-archive-keyring.gpg
  [ -e "$KEY" ] || die "Debian keyring not found ($KEY)"
  sudo tee /etc/apt/sources.list.d/debian-backports.sources >/dev/null <<EOT
Types: deb
URIs: http://deb.debian.org/debian/
Suites: trixie-backports
Components: main contrib non-free non-free-firmware
Signed-By: $KEY
EOT
  sudo apt-get update || die "apt update failed after adding backports"
fi

say "Installing Mesa from backports"
PK=(mesa-vulkan-drivers mesa-libgallium libgl1-mesa-dri libegl-mesa0 libglx-mesa0 libgbm1)
if [ -n "$MESA_VERSION" ]; then
  sudo apt-get install -y --allow-downgrades "${PK[@]/%/=$MESA_VERSION}" \
    || die "Mesa $MESA_VERSION is not in the repositories any more. Empty MESA_VERSION in config.env"
else sudo apt-get install -y -t trixie-backports "${PK[@]}" || die "Mesa install failed"; fi
ok "Mesa $(dpkg-query -W -f='${Version}' mesa-vulkan-drivers)"

say "Boot settings"
keep_original "$CFG"; keep_original "$CMD"
sudo sed -i '/^# >>> pi5-handheld/,/^# <<< pi5-handheld/d' "$CFG"
{
  echo "# >>> pi5-handheld"; echo "[all]"
  grep -q '^dtparam=i2c_arm=on' "$CFG" || echo "dtparam=i2c_arm=on"
  grep -q '^dtoverlay=pwm-2chan' "$CFG" || echo "dtoverlay=pwm-2chan,pin=12,func=4"
  if [ "$OVERCLOCK" = yes ]; then printf 'arm_boost=1\narm_freq=3000\nv3d_freq=1000\nover_voltage_delta=50000\n'; fi
  echo "# <<< pi5-handheld"
} | sudo tee -a "$CFG" >/dev/null
ok "$CFG (original: $CFG.before-handheld)"
LINE=$(head -1 "$CMD")
case "$LINE" in *video=HDMI-A-1:*) ;; *) LINE="$LINE $VIDEO_MAIN";; esac
case "$LINE" in *video=HDMI-A-2:*) ;; *) LINE="$LINE $VIDEO_TV";; esac
echo "$LINE" | sudo tee "$CMD" >/dev/null
ok "$CMD (one line, root= untouched)"
echo i2c-dev | sudo tee /etc/modules-load.d/i2c-dev.conf >/dev/null
sudo install -D -m 644 "$REPO/system/99-wifi-powersave-off.conf" /etc/NetworkManager/conf.d/99-wifi-powersave-off.conf
ok "I2C module and Wi-Fi power saving off"
say "Step 10 done. Reboot now: sudo reboot"
