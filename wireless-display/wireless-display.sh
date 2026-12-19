#!/bin/bash
# Wireless display for RetroPie: shows the console on a TV with Sunshine + Moonlight.
# No argument = the menu. Also: on | tv | off | status
DIR=/opt/retropie/supplementary/wireless-display
ME="$DIR/wireless-display.sh"
ROOT="sudo -n /usr/local/sbin/wireless-display-root"
CONF=/opt/retropie/configs/all/wireless-display.conf
uid=$(id -u)
HOME=$(getent passwd "$uid" | cut -d: -f6); export HOME
export XDG_RUNTIME_DIR="/run/user/$uid"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
unset DISPLAY WAYLAND_DISPLAY
STATE="/dev/shm/wireless-display.$uid"       # gone after a restart: always starts on the console screen
LOG="/dev/shm/wireless-display-$uid.log"
SUN="$HOME/.config/sunshine/sunshine.conf"
ES='emulationstation/emulationstation( |$)'

AUDIO=ondemand; CONSOLE=; TV=                # written by install.sh
[ -r "$CONF" ] && . "$CONF"

mode()    { cat "$STATE" 2>/dev/null || echo off; }
address() { hostname -I | tr ' ' '\n' | grep -m1 -E '^[0-9]+\.'; }
bg()      { setsid nohup "$@" >>"$LOG" 2>&1 </dev/null & }
running() { pgrep -u "$uid" -x "$1" >/dev/null; }

# ---------------------------------------------------------------- sound
# ondemand: the console uses plain ALSA, PipeWire runs only while streaming.
# system:   PipeWire or PulseAudio was already in use, nothing is changed.
audio_on() {
  [ "$AUDIO" = ondemand ] || return 0
  if ! running pipewire; then
    $ROOT sound save
    cp "$HOME/.asoundrc.pipewire" "$HOME/.asoundrc"
    bg pipewire; sleep 1; bg wireplumber; bg pipewire-pulse
  fi
  local i; for i in {1..20}; do pactl info >/dev/null 2>&1 && return 0; sleep 0.5; done
  return 1
}
audio_off() {
  [ "$AUDIO" = ondemand ] || return 0
  local p; for p in pipewire-pulse wireplumber pipewire; do pkill -u "$uid" -x "$p"; done
  if [ -f "$HOME/.asoundrc.alsa-direct" ]; then cp "$HOME/.asoundrc.alsa-direct" "$HOME/.asoundrc"; else rm -f "$HOME/.asoundrc"; fi
  sleep 1; $ROOT sound restore
}

# ------------------------------------------------------------- Sunshine
sun_stop() {
  pkill -u "$uid" -x sunshine || return 0
  local i; for i in {1..20}; do running sunshine || return 0; sleep 0.25; done
  pkill -9 -u "$uid" -x sunshine
}
sun_start() {
  local ip; ip=$(address)
  if [ -n "$ip" ]; then                      # the web page refuses other addresses
    sed -i '/^csrf_allowed_origins/d' "$SUN"; echo "csrf_allowed_origins = https://$ip:47990" >> "$SUN"
  fi
  $ROOT setcap; bg sunshine "$SUN"; sleep 3; running sunshine
}

# ---------------------------------------------------- EmulationStation
es_restart() {                               # needed when the picture changes connector
  pgrep -f "$ES" >/dev/null || return 0
  touch /tmp/es-restart; pkill -f "$ES"; sleep 4
  local i; for i in {1..40}; do pgrep -f "$ES" >/dev/null && break; sleep 0.5; done
  sleep 3
}

# ---------------------------------------------------------------- modes
set_mode() {                                 # off | on | tv
  local new=$1 old; old=$(mode)
  echo "--- $(date '+%F %T') $old -> $new" >>"$LOG"
  sun_stop
  if [ "$new" = off ]; then audio_off; else audio_on || echo "no sound server" >>"$LOG"; fi
  if [ "$new" = tv ] && [ "$old" != tv ]; then
    if $ROOT screen "$CONSOLE" "$TV"; then $ROOT touch off; es_restart
    else echo "could not move the picture to $TV" >>"$LOG"; new=on; fi
  elif [ "$old" = tv ] && [ "$new" != tv ]; then
    $ROOT screen "$TV" "$CONSOLE"; $ROOT touch on; es_restart
  fi
  if [ "$new" = off ]; then rm -f "$STATE"; return 0; fi
  echo "$new" > "$STATE"; sun_start
}

# ----------------------------------------------------------------- menu
D=(dialog --backtitle "Wireless display")
say() { "${D[@]}" --title "$1" --msgbox "$2" 0 66; }
help_tv() {
  say "Connect a TV" "1. On the TV, install the Moonlight app.\n\n2. Here, choose: Console screen + TV.\n\n3. Open Moonlight on the TV and pick $(hostname).\nNot listed? Add this address: $(address)\n\n4. The TV shows a 4-digit PIN. On a phone or computer, open\nhttps://$(address):47990\nlog in, open the PIN page and type it.\n\n5. In Moonlight, start Desktop.\n\nSteps 3 and 4 are needed only once per TV."
}
menu() {
  local m now c opt rc t esc_t=0 esc_n=0 last=1
  while true; do
    m=$(mode); [ "$m" != off ] && ! running sunshine && m=stopped
    case $m in off) now="console screen only";; on) now="console screen + TV";; tv) now="TV only";; *) now="streaming stopped by itself, choose a mode again";; esac
    opt=(1 "Console screen only (streaming off)" 2 "Console screen + TV")
    [ -n "$CONSOLE" ] && [ -n "$TV" ] && opt+=(3 "TV only (console screen off)")
    opt+=(4 "How to connect a TV" 5 "Show the log")
    c=$("${D[@]}" --title "Wireless display" --cancel-label "Back" --default-item "$last" --menu "Now: $now\nConsole address: $(address)" 16 66 6 "${opt[@]}" 3>&1 1>&2 2>&3); rc=$?
    case $rc in
      0) last=$c;;
      1) return;;                                 # Back
      *) t=$SECONDS                               # Esc or a key sent too fast: show the menu again
         [ $((t - esc_t)) -gt 2 ] && esc_n=0
         esc_t=$t; esc_n=$((esc_n + 1))
         [ $esc_n -ge 4 ] && return; continue;;
    esac
    case $c in
      1|2)
        local new=off; [ "$c" = 2 ] && new=on
        if [ "$(mode)" = tv ]; then
          "${D[@]}" --infobox "The picture comes back to the console in about 10 seconds." 5 66
          bg "$ME" _switch $new; sleep 2; return
        fi
        "${D[@]}" --infobox "One moment..." 3 30
        if set_mode $new; then
          if [ $new = on ]; then say "Streaming is on" "On the TV, open Moonlight, pick $(hostname), then Desktop.\n\nFirst time with this TV? See: How to connect a TV."
          else say "Streaming is off" "The picture and the sound are on the console."; fi
        else say "Streaming did not start" "See: Show the log."; fi;;
      3)
        "${D[@]}" --title "TV only" --yesno "The console screen goes dark and the picture moves to the TV in about 10 seconds.\n\nConnect Moonlight at least once with 'Console screen + TV' before using this mode.\n\nTo come back: RetroPie menu on the TV, Wireless display, option 1.\nNo picture on the TV? Restart the console: it always starts on its own screen.\n\nContinue?" 0 66 || continue
        bg "$ME" _switch tv; sleep 2; return;;
      4) help_tv;;
      5) if [ -s "$LOG" ]; then tail -n 200 "$LOG" > "$LOG.txt"; "${D[@]}" --title "Log" --textbox "$LOG.txt" 20 76; else say "Log" "Nothing yet."; fi;;
    esac
  done
}

case "${1:-menu}" in
  menu) menu; clear;;
  on|off) if [ "$(mode)" = tv ]; then bg "$ME" _switch "$1"; else set_mode "$1"; fi;;
  tv) [ -n "$TV" ] || { echo "TV only needs a free HDMI port, see README.md"; exit 1; }; bg "$ME" _switch tv;;
  status) echo "mode: $(mode)"; running sunshine && echo "Sunshine: running" || echo "Sunshine: stopped"; echo "sound: $AUDIO"; echo "address: $(address)"; echo "screens: console ${CONSOLE:-?}, TV only ${TV:-not available}";;
  _switch) sleep 3; set_mode "$2";;           # lets the menu close first
  _boot) running sunshine && exit 0; rm -f "$STATE"
         [ "$AUDIO" = ondemand ] && [ -f "$HOME/.asoundrc.alsa-direct" ] && cp "$HOME/.asoundrc.alsa-direct" "$HOME/.asoundrc"
         $ROOT sound restore; exit 0;;
  _onstart)                                  # an emulator that starts X takes the screen away from Sunshine
         for _ in {1..40}; do pgrep -x 'Xorg|X' >/dev/null && { sleep 4; sun_stop; sun_start; break; }; sleep 0.5; done;;
  *) echo "usage: $0 [on|tv|off|status]"; exit 1;;
esac
