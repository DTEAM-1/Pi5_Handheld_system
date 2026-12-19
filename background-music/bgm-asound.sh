#!/bin/bash
# Makes sure the ALSA files have what the background music needs:
#   ~/.asoundrc.alsa-direct  shared output (dmix) + "bgm" device with its own volume (BGM)
#   ~/.asoundrc.pipewire     "bgm" device through PipeWire (Wireless display: music on the TV)
# Run as the console user. Card number: first argument, or the one already in the file.
# Called by install.sh and by wireless-display/install.sh. Safe to run again.
set -uo pipefail
D="$HOME/.asoundrc.alsa-direct"; P="$HOME/.asoundrc.pipewire"
card_in() { sed -nE 's/.*"(plug)?hw:([0-9]+).*/\2/p; s/^[[:space:]]*(defaults\.(pcm|ctl)\.)?card[[:space:]]+([0-9]+).*/\3/p' "$1" 2>/dev/null | head -1; }
N="${1:-}"
[ -n "$N" ] || N=$(card_in "$D"); [ -n "$N" ] || N=$(card_in "$HOME/.asoundrc")
[[ "$N" =~ ^[0-9]+$ ]] || { echo "bgm-asound: no sound card number, give it as first argument" >&2; exit 1; }

bgm_block() {      # bgm_block <slave pcm>
  cat <<EOB

pcm.bgm {
  type plug
  slave.pcm "bgmvol"
}

pcm.bgmvol {
  type softvol
  slave.pcm "$1"
  control {
    name "BGM"
    card $N
  }
  min_dB -60.0
  max_dB 0.0
}
EOB
}

# Console sound (no streaming): everything goes through dmix, so the music,
# the menu sounds and the videos of EmulationStation can play at the same time.
if ! { grep -q 'type dmix' "$D" 2>/dev/null && grep -q '^pcm.bgm' "$D"; }; then
  [ -f "$D" ] && [ ! -f "$D.before-background-music" ] && cp -p "$D" "$D.before-background-music"
  cat > "$D" <<EOB
pcm.!default {
  type asym
  playback.pcm {
    type plug
    slave.pcm "output"
  }
  capture.pcm {
    type plug
    slave.pcm "input"
  }
}

pcm.output {
  type dmix
  ipc_key 5978
  ipc_key_add_uid false
  ipc_perm 0666
  slave {
    pcm "hw:$N,0"
    rate 48000
    format S16_LE
    channels 2
    period_size 512
    buffer_size 2048
  }
}

pcm.input {
  type hw
  card $N
}

ctl.!default {
  type hw
  card $N
}
EOB
  bgm_block output >> "$D"
  echo "   $D written (card $N)"
fi

# Streaming with Wireless display: same device name, through PipeWire
if [ -f "$P" ] && ! grep -q '^pcm.bgm' "$P"; then bgm_block default >> "$P"; echo "   $P: bgm device added"; fi

# The file in use, unless a stream is running right now
if [ ! -f "/dev/shm/wireless-display.$(id -u)" ] && ! grep -qs pipewire "$HOME/.asoundrc"; then
  [ -e "$HOME/.asoundrc" ] && [ ! -O "$HOME/.asoundrc" ] && sudo chown "$(id -u):$(id -g)" "$HOME/.asoundrc"
  if ! cmp -s "$D" "$HOME/.asoundrc"; then
    [ -f "$HOME/.asoundrc" ] && [ ! -f "$HOME/.asoundrc.before-background-music" ] && cp -p "$HOME/.asoundrc" "$HOME/.asoundrc.before-background-music"
    cp "$D" "$HOME/.asoundrc"
  fi
fi
exit 0
