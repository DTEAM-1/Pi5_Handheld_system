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
  [ -e "/dev/shm/bluetooth-headphones.$(id -u)" ] && bash /opt/retropie/supplementary/bluetooth-headphones/bluetooth-headphones.sh off >/dev/null 2>&1  # bluetooth-headphones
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
# Texts follow the EmulationStation language (UI settings > Language). "\n" is
# turned into a line break by dialog; @HOST@ and @IP@ are filled in below.
ES_SETTINGS=/opt/retropie/configs/all/emulationstation/es_settings.cfg
texts() {
  local l; l=$(sed -n 's/.*name="Language" value="\([^"]*\)".*/\1/p' "$ES_SETTINGS" 2>/dev/null | head -1)
  if [ "$l" = fr ]; then
    T_TITLE="Écran sans fil"; T_BACK="Retour"; T_YES="Oui"; T_NO="Non"; T_EXIT="Fermer"
    T_OFF="Écran de la console seulement (diffusion coupée)"; T_ON="Écran de la console + téléviseur"
    T_TV="Téléviseur seulement (écran de la console éteint)"; T_HOWTO="Connecter un téléviseur"; T_CONNECT_TITLE="Connecter un téléviseur"; T_SHOWLOG="Voir le journal"
    T_NOW_OFF="écran de la console seulement"; T_NOW_ON="écran de la console + téléviseur"; T_NOW_TV="téléviseur seulement"
    T_NOW_STOP="la diffusion s'est arrêtée d'elle-même, choisissez de nouveau un mode"
    T_NOW="Maintenant :"; T_ADDR="Adresse de la console :"
    T_BACKSOON="L'image revient sur la console dans environ 10 secondes."; T_WAIT="Un instant..."
    T_STARTED="Diffusion activée"; T_STARTED_MSG="Sur le téléviseur, ouvrez Moonlight, choisissez @HOST@, puis Desktop.\n\nPremière fois avec ce téléviseur ? Voir : Connecter un téléviseur."
    T_STOPPED="Diffusion coupée"; T_STOPPED_MSG="L'image et le son sont sur la console."
    T_FAILED="La diffusion n'a pas démarré"; T_FAILED_MSG="Voir : Voir le journal."
    T_TVONLY="Téléviseur seulement"
    T_TVONLY_MSG="L'écran de la console s'éteint et l'image passe au téléviseur dans environ 10 secondes.\n\nConnectez Moonlight au moins une fois avec « Écran de la console + téléviseur » avant d'utiliser ce mode.\n\nPour revenir : menu RetroPie sur le téléviseur, Écran sans fil, option 1.\nPas d'image sur le téléviseur ? Redémarrez la console : elle démarre toujours sur son propre écran.\n\nContinuer ?"
    T_LOG="Journal"; T_LOG_EMPTY="Rien pour l'instant."
    T_CONNECT="1. Sur le téléviseur, installez l'application Moonlight.\n\n2. Ici, choisissez : Écran de la console + téléviseur.\n\n3. Ouvrez Moonlight sur le téléviseur et choisissez @HOST@.\nAbsente de la liste ? Ajoutez cette adresse : @IP@\n\n4. Le téléviseur affiche un NIP à 4 chiffres. Sur un téléphone ou un ordinateur, ouvrez\nhttps://@IP@:47990\nconnectez-vous, ouvrez la page PIN et tapez-le.\n\n5. Dans Moonlight, lancez Desktop.\n\nLes étapes 3 et 4 ne se font qu'une fois par téléviseur."
  else
    T_TITLE="Wireless display"; T_BACK="Back"; T_YES="Yes"; T_NO="No"; T_EXIT="EXIT"
    T_OFF="Console screen only (streaming off)"; T_ON="Console screen + TV"
    T_TV="TV only (console screen off)"; T_HOWTO="How to connect a TV"; T_CONNECT_TITLE="Connect a TV"; T_SHOWLOG="Show the log"
    T_NOW_OFF="console screen only"; T_NOW_ON="console screen + TV"; T_NOW_TV="TV only"
    T_NOW_STOP="streaming stopped by itself, choose a mode again"
    T_NOW="Now:"; T_ADDR="Console address:"
    T_BACKSOON="The picture comes back to the console in about 10 seconds."; T_WAIT="One moment..."
    T_STARTED="Streaming is on"; T_STARTED_MSG="On the TV, open Moonlight, pick @HOST@, then Desktop.\n\nFirst time with this TV? See: How to connect a TV."
    T_STOPPED="Streaming is off"; T_STOPPED_MSG="The picture and the sound are on the console."
    T_FAILED="Streaming did not start"; T_FAILED_MSG="See: Show the log."
    T_TVONLY="TV only"
    T_TVONLY_MSG="The console screen goes dark and the picture moves to the TV in about 10 seconds.\n\nConnect Moonlight at least once with 'Console screen + TV' before using this mode.\n\nTo come back: RetroPie menu on the TV, Wireless display, option 1.\nNo picture on the TV? Restart the console: it always starts on its own screen.\n\nContinue?"
    T_LOG="Log"; T_LOG_EMPTY="Nothing yet."
    T_CONNECT="1. On the TV, install the Moonlight app.\n\n2. Here, choose: Console screen + TV.\n\n3. Open Moonlight on the TV and pick @HOST@.\nNot listed? Add this address: @IP@\n\n4. The TV shows a 4-digit PIN. On a phone or computer, open\nhttps://@IP@:47990\nlog in, open the PIN page and type it.\n\n5. In Moonlight, start Desktop.\n\nSteps 3 and 4 are needed only once per TV."
  fi
  D=(dialog --backtitle "$T_TITLE")
}
fill() { local t=${1//@HOST@/$(hostname)}; printf '%s' "${t//@IP@/$(address)}"; }
say() { "${D[@]}" --title "$1" --msgbox "$(fill "$2")" 0 66; }
help_tv() { say "$T_CONNECT_TITLE" "$T_CONNECT"; }
menu() {
  local m now c opt rc t esc_t=0 esc_n=0 last=1
  texts
  while true; do
    m=$(mode); [ "$m" != off ] && ! running sunshine && m=stopped
    case $m in off) now="$T_NOW_OFF";; on) now="$T_NOW_ON";; tv) now="$T_NOW_TV";; *) now="$T_NOW_STOP";; esac
    opt=(1 "$T_OFF" 2 "$T_ON")
    [ -n "$CONSOLE" ] && [ -n "$TV" ] && opt+=(3 "$T_TV")
    opt+=(4 "$T_HOWTO" 5 "$T_SHOWLOG")
    c=$("${D[@]}" --title "$T_TITLE" --cancel-label "$T_BACK" --default-item "$last" --menu "$T_NOW $now\n$T_ADDR $(address)" 16 66 6 "${opt[@]}" 3>&1 1>&2 2>&3); rc=$?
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
          "${D[@]}" --infobox "$T_BACKSOON" 5 66
          bg "$ME" _switch $new; sleep 2; return
        fi
        "${D[@]}" --infobox "$T_WAIT" 3 30
        if set_mode $new; then
          if [ $new = on ]; then say "$T_STARTED" "$T_STARTED_MSG"
          else say "$T_STOPPED" "$T_STOPPED_MSG"; fi
        else say "$T_FAILED" "$T_FAILED_MSG"; fi;;
      3)
        "${D[@]}" --title "$T_TVONLY" --yes-label "$T_YES" --no-label "$T_NO" --yesno "$T_TVONLY_MSG" 0 66 || continue
        bg "$ME" _switch tv; sleep 2; return;;
      4) help_tv;;
      5) if [ -s "$LOG" ]; then tail -n 200 "$LOG" > "$LOG.txt"; "${D[@]}" --title "$T_LOG" --exit-label "$T_EXIT" --textbox "$LOG.txt" 20 76; else say "$T_LOG" "$T_LOG_EMPTY"; fi;;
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
