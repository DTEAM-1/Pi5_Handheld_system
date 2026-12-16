#!/bin/bash
# Sunshine + PipeWire, used only when the wireless option is on
. "$(dirname "$0")/lib.sh"
say "PipeWire from backports"
sudo apt-get install -y -t trixie-backports pipewire-pulse pipewire-alsa wireplumber || die "PipeWire install failed"
sudo apt-get install -y pulseaudio-utils || die "apt failed"
# The menu script starts them when needed. Masked = no cost while playing on the console.
systemctl --user mask --now pipewire.service pipewire.socket pipewire-pulse.service pipewire-pulse.socket wireplumber.service >/dev/null 2>&1
ok "PipeWire stays off until the wireless option is used"

say "Sunshine"
if command -v sunshine >/dev/null; then ok "$(dpkg-query -W -f='${Version}' sunshine 2>/dev/null) already installed"
else
  URL=$(curl -fsSL "https://api.github.com/repos/$SUNSHINE_REPO/releases/tags/$SUNSHINE_TAG" \
        | grep -o '"browser_download_url": *"[^"]*"' | cut -d'"' -f4 | grep -i trixie | grep -i arm64 | grep '\.deb$' | head -1)
  [ -n "$URL" ] || die "no Trixie arm64 package in $SUNSHINE_TAG: see https://github.com/$SUNSHINE_REPO/releases and edit config.env"
  echo "   $URL"
  curl -fL "$URL" -o /tmp/sunshine.deb && sudo apt-get install -y /tmp/sunshine.deb || die "Sunshine install failed"
  rm -f /tmp/sunshine.deb
fi
sudo setcap cap_sys_admin+p "$(readlink -f "$(command -v sunshine)")" && ok "screen capture allowed"
systemctl --user disable --now sunshine.service >/dev/null 2>&1

F="$HOME_PI/.config/sunshine/sunshine.conf"
if [ ! -f "$F" ]; then
  install -D -m 644 "$REPO/system/sunshine.conf" "$F"
  echo "csrf_allowed_origins = https://$(hostname -I | awk '{print $1}'):47990" >> "$F"; ok "$F"
fi
[ -f "$HOME_PI/.asoundrc.pipewire" ] || printf 'pcm.!default { type pipewire }\nctl.!default { type pipewire }\n' > "$HOME_PI/.asoundrc.pipewire"

say "Menu entry"
M="$HOME_PI/RetroPie/retropiemenu/ecran-sans-fil.sh"
if [ -f "$M" ]; then ok "ecran-sans-fil is in the RetroPie menu"; else warn "$M is missing: it comes from settings/ (step 50)"; fi
say "Step 60 done. Last part by hand (password, pairing the TV): docs/WIRELESS_DISPLAY.md"
