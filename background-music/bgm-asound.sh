#!/bin/bash
# Gives the background music its own ALSA device, "bgm", with its own volume (BGM).
# Run as the console user. Safe to run again: files that already have it are left alone.
#
#   bgm-asound.sh [card]
#
# Sound card:  first argument, BGM_CARD, the one already used in ~/.asoundrc,
#              a USB adapter, the system default, then the first card.
# Output:      BGM_DEVICE (default: the first playback device of the card).
# Mode:        BGM_AUDIO=alsa | system   (default: found by itself)
#   alsa    nothing mixes the sound: the output is shared through dmix, so the music,
#           the menu sounds and the videos of EmulationStation can play together
#           (~/.asoundrc.alsa-direct, copied to ~/.asoundrc).
#   system  PipeWire or PulseAudio already mixes: only the "bgm" device is added.
# With Wireless display (~/.asoundrc.pipewire), "bgm" goes through PipeWire while streaming.
set -uo pipefail
D="$HOME/.asoundrc.alsa-direct"; R="$HOME/.asoundrc"; P="$HOME/.asoundrc.pipewire"
WCONF=/opt/retropie/configs/all/wireless-display.conf
A_PROC="${BGM_PROC:-/proc/asound}"     # BGM_PROC: for tests only
say() { echo "   $*"; }

card_in() { sed -nE 's/.*"(plug)?hw:([0-9]+).*/\2/p; s/^[[:space:]]*(defaults\.(pcm|ctl)\.)?card[[:space:]]+([0-9]+).*/\3/p' "$1" 2>/dev/null | head -1; }

N="${1:-${BGM_CARD:-}}"
[ -n "$N" ] || N=$(card_in "$D")
[ -n "$N" ] || N=$(card_in "$R")
if [ -z "$N" ]; then for f in $A_PROC/card*/usbid; do [ -r "$f" ] && { f=${f%/usbid}; N=${f##*card}; break; }; done; fi
[ -n "$N" ] || N=$(card_in /etc/asound.conf)
if [ -z "$N" ]; then                       # first card that is not a Pi HDMI output, else the first one
  for c in $A_PROC/card[0-9]*; do [ -d "$c" ] || continue
    case "$(cat "$c/id" 2>/dev/null)" in vc4hdmi*) [ -z "${F:-}" ] && F=${c##*card};; *) N=${c##*card}; break;; esac
  done
  N=${N:-${F:-}}
fi
[[ "$N" =~ ^[0-9]+$ ]] || { echo "bgm-asound: no sound card found, give its number: BGM_CARD=<n> (aplay -l)" >&2; exit 1; }
ID=$(cat "$A_PROC/card$N/id" 2>/dev/null || echo "?")
DEV="${BGM_DEVICE:-}"
if [ -z "$DEV" ]; then
  DEV=$(ls -d $A_PROC/card"$N"/pcm*p 2>/dev/null | head -1 | sed -E 's/.*pcm([0-9]+)p$/\1/')
  DEV=${DEV:-0}
fi

MODE="${BGM_AUDIO:-}"
if [ -z "$MODE" ]; then
  if [ -r "$WCONF" ] && grep -q '^AUDIO=system' "$WCONF"; then MODE=system
  elif [ -r "$WCONF" ]; then MODE=alsa                   # Wireless display: plain ALSA when not streaming
  elif ! grep -qs 'type dmix' "$D" && { XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" pactl info >/dev/null 2>&1 \
       || pgrep -u "$(id -u)" -x 'pipewire-pulse|pulseaudio' >/dev/null; }; then MODE=system
  else MODE=alsa; fi
fi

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
add_bgm() {        # add_bgm <file> <slave pcm>: only when the file has no bgm device yet
  [ -f "$1" ] && grep -q '^pcm.bgm' "$1" && return 0
  [ -f "$1" ] && [ ! -f "$1.before-background-music" ] && cp -p "$1" "$1.before-background-music"
  bgm_block "$2" >> "$1"; say "$1: bgm device added"
}
streaming() { [ -f "/dev/shm/wireless-display.$(id -u)" ] || grep -qs pipewire "$R"; }
use_direct() {     # the console file becomes ~/.asoundrc, unless a stream is running right now
  streaming && return 0
  [ -e "$R" ] && [ ! -O "$R" ] && sudo chown "$(id -u):$(id -g)" "$R"
  if ! cmp -s "$D" "$R"; then
    [ -f "$R" ] && [ ! -f "$R.before-background-music" ] && cp -p "$R" "$R.before-background-music"
    cp "$D" "$R"
  fi
}

if [ "$MODE" = system ]; then
  add_bgm "$R" default
  say "sound: system mixer (PipeWire / PulseAudio), card $N ($ID) for the BGM volume"
elif [[ "$ID" == vc4hdmi* ]]; then
  # The HDMI output of the Pi takes IEC958 frames, which dmix cannot mix
  if [ -f "$D" ]; then add_bgm "$D" default; use_direct; else add_bgm "$R" default; fi
  say "sound: card $N ($ID), Pi HDMI: plain ALSA cannot share it, menu sounds may be"
  say "       silent while the music plays. A USB or analog output, or PipeWire, avoids it."
else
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
    pcm "hw:$N,$DEV"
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
    say "$D written"
  fi
  use_direct
  say "sound: card $N ($ID), device $(sed -nE 's/.*"hw:[0-9]+,([0-9]+)".*/\1/p' "$D" | head -1), shared through dmix"
fi

# Streaming with Wireless display: the same device name, through PipeWire
[ -f "$P" ] && add_bgm "$P" default
exit 0
