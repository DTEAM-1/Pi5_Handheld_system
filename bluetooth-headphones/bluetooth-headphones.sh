#!/bin/bash
# Bluetooth headphones for RetroPie: sends the sound of the console to Bluetooth headphones.
# No argument = the menu. Also: on [address] | off | status
CONF=/opt/retropie/configs/all/bluetooth-headphones.conf
BGM=/opt/retropie/configs/imp/bgm/bgm-ctl.sh
uid=$(id -u)
HOME=$(getent passwd "$uid" | cut -d: -f6); export HOME
export XDG_RUNTIME_DIR="/run/user/$uid"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
STATE="/dev/shm/bluetooth-headphones.$uid"   # address in use; gone after a restart
LOG="/dev/shm/bluetooth-headphones-$uid.log"
LEVELS="$HOME/.config/bluetooth-headphones.alsa"
SEARCH=12                                    # seconds before the list is shown

AUDIO=ondemand; VOLUME=40; LAST=             # AUDIO is written by install.sh
[ -r "$CONF" ] && . "$CONF"
[[ $VOLUME =~ ^[0-9]+$ ]] || VOLUME=40

setting() { sed -i "/^$1=/d" "$CONF" 2>/dev/null; echo "$1=$2" >> "$CONF"; }
log()     { echo "$(date '+%F %T') $*" >> "$LOG"; }
bg()      { setsid nohup "$@" >>"$LOG" 2>&1 </dev/null & }
running() { pgrep -u "$uid" -x "$1" >/dev/null; }
bt()      { timeout "${T:-10}" bluetoothctl "$@" </dev/null 2>>"$LOG"; }

# ------------------------------------------------------------ Bluetooth
is_mac()    { [[ $1 =~ ^([0-9A-F]{2}:){5}[0-9A-F]{2}$ ]]; }
info()      { bt info "$1"; }
has()       { info "$1" | grep -q "$2: yes"; }
name() {
  local n; n=$(info "$1" | sed -n 's/^[[:space:]]*Alias: //p' | head -1 | tr -d '\\' | tr -d '[:cntrl:]')
  while [ "${n:0:1}" = - ]; do n=${n:1}; done
  echo "${n:-$1}"
}
macs()      { bt devices "$@" | awk '$1=="Device"{print $2}'; }
is_audio()  { grep -qE 'Icon: audio-|UUID: Audio Sink' <<<"$1"; }     # never a joypad
paired()    { local m; for m in $(macs Paired); do is_audio "$(info "$m")" && echo "$m"; done; }
bt_ready()  {
  systemctl is-active -q bluetooth || sudo -n systemctl start bluetooth 2>>"$LOG"
  local i; for i in {1..10}; do bt show | grep -q Controller && break; sleep 0.5; done
  bt show | grep -q 'Powered: yes' || bt power on >>"$LOG"
  bt show | grep -q 'Powered: yes'
}
SCAN=
scan_start() { scan_stop; bluetoothctl --timeout 170 scan bredr </dev/null >/dev/null 2>&1 & SCAN=$!; }
scan_stop()  { [ -n "$SCAN" ] && { kill "$SCAN"; wait "$SCAN"; } 2>/dev/null; SCAN=; }
trap scan_stop EXIT

# ---------------------------------------------------------------- sound
# ondemand: the console uses plain ALSA, PipeWire runs only while headphones are used.
# system:   PipeWire was already in use, only the default output changes.
audio_on() {
  local i
  if [ "$AUDIO" = ondemand ] && ! running pipewire; then
    mkdir -p "$HOME/.config"; alsactl -L -f "$LEVELS" store 2>>"$LOG"
    bg pipewire; sleep 1; bg wireplumber; bg pipewire-pulse
  fi
  for i in {1..20}; do pactl info >/dev/null 2>&1 && break; sleep 0.5; done
  for i in {1..20}; do bt show | grep -q 'Audio Source' && return 0; sleep 0.5; done
  log "PipeWire has no Bluetooth sound"; return 1
}
default_sound() {
  if [ -f "$HOME/.asoundrc.alsa-direct" ]; then cp "$HOME/.asoundrc.alsa-direct" "$HOME/.asoundrc"
  elif cmp -s "$HOME/.asoundrc" "$HOME/.asoundrc.pipewire"; then rm -f "${HOME:?}/.asoundrc"; fi
}
levels_back() {
  [ -f "$LEVELS" ] || return 0
  alsactl -L -f "$LEVELS" restore 2>>"$LOG"; rm -f "${HOME:?}/.config/bluetooth-headphones.alsa"
}
audio_off() {
  pkill -u "$uid" -f 'client-name=bt-silence'
  [ "$AUDIO" = ondemand ] || return 0
  local p; for p in pipewire-pulse wireplumber pipewire; do pkill -u "$uid" -x "$p"; done
  default_sound; sleep 1; levels_back
}
music_stop()  { [ -f "$BGM" ] && bash "$BGM" stop </dev/null >/dev/null 2>&1; }
sink()        { pactl list short sinks 2>/dev/null | awk -v m="bluez_output.${1//:/_}" 'index($2,m)==1{print $2; exit}'; }
wireless()    { [ -e "/dev/shm/wireless-display.$uid" ] || running sunshine; }

set_off() {
  local m
  log off; music_stop
  m=$(cat "$STATE" 2>/dev/null); rm -f "/dev/shm/bluetooth-headphones.${uid:?}"
  [ "$AUDIO" = system ] && pw-metadata -n settings 0 clock.force-quantum 0 >/dev/null 2>&1
  audio_off
  is_mac "$m" && T=5 bt disconnect "$m" >>"$LOG"
  return 0
}
# connect <address>: pairs if needed, then moves the sound. 0 = done
connect() {
  local m=$1 s= i o was=no
  is_mac "$m" || return 1
  [ -f "$STATE" ] && was=yes
  log "connect $m"
  audio_on || { if [ $was = yes ]; then set_off; else audio_off; fi; return 1; }
  for o in $(paired); do [ "$o" != "$m" ] && has "$o" Connected && bt disconnect "$o" >>"$LOG"; done
  for i in 1 2 3; do
    has "$m" Paired || T=25 bt --agent NoInputNoOutput --timeout 20 pair "$m" >>"$LOG"
    bt trust "$m" >>"$LOG"
    has "$m" Connected || T=20 bt --timeout 15 connect "$m" >>"$LOG"
    for o in {1..16}; do s=$(sink "$m"); [ -n "$s" ] && break; sleep 0.5; done
    [ -n "$s" ] && has "$m" Paired && break
    s=; sleep 1
  done
  if [ -z "$s" ]; then
    log "failed"
    if [ $was = yes ]; then set_off; else audio_off; fi
    return 1
  fi
  music_stop
  pactl set-default-sink "$s"; pactl set-sink-volume "$s" "$VOLUME%"
  # a microphone in use must not switch the headphones to phone quality
  wpctl settings bluetooth.autoswitch-to-headset-profile false >>"$LOG" 2>&1
  # steady buffer and a silent stream: no jump in the sound between the music and the videos
  pw-metadata -n settings 0 clock.force-quantum 512 >/dev/null 2>>"$LOG"
  pkill -u "$uid" -f 'client-name=bt-silence'
  bg pacat --playback --raw --format=s16le --rate=48000 --channels=2 --latency-msec=200 \
     --client-name=bt-silence --device="$s" /dev/zero
  [ "$AUDIO" = ondemand ] && cp "$HOME/.asoundrc.pipewire" "$HOME/.asoundrc"
  echo "$m" > "$STATE"; setting LAST "$m"; LAST=$m
  log "sound on $s"
}

# ----------------------------------------------------------------- menu
# Texts follow the EmulationStation language (UI settings > Language).
ES_SETTINGS=/opt/retropie/configs/all/emulationstation/es_settings.cfg
texts() {
  local l; l=$(sed -n 's/.*name="Language" value="\([^"]*\)".*/\1/p' "$ES_SETTINGS" 2>/dev/null | head -1)
  if [ "$l" = fr ]; then
    T_TITLE="Écouteurs Bluetooth"; T_BACK="Retour"; T_YES="Oui"; T_NO="Non"; T_EXIT="Fermer"; T_NOW="Son actuel :"
    T_SPK="haut-parleurs de la console"; T_LOST="écouteurs déconnectés, son sur la console"
    T_M1="Haut-parleurs de la console (par défaut)"; T_M2="Connecter mes écouteurs"; T_M3="Rechercher des écouteurs"
    T_M4="Volume des écouteurs"; T_M5="Oublier des écouteurs (annuler le jumelage)"; T_M6="Voir le journal"
    T_WAIT="Un instant..."; T_CONN="Connexion à"; T_SEARCHING="Mettez vos écouteurs en mode jumelage."
    T_FOUND="Écouteurs trouvés. Choisissez les vôtres :"; T_NONE="Aucun écouteur trouvé.\nMettez-les en mode jumelage et coupez le Bluetooth du téléphone."
    T_AGAIN="Rechercher de nouveau"; T_KNOWN="déjà jumelé"; T_WHICH="Quels écouteurs ?"
    T_OK="Écouteurs connectés"; T_OK_MSG="Le son de la console passe dans"
    T_BAD="Connexion impossible"; T_BAD_MSG="Le son reste sur la console.\n\nSortez les écouteurs du boîtier, coupez le Bluetooth du téléphone et réessayez. S'ils ont été jumelés à un autre appareil, remettez-les en mode jumelage."
    T_OFF="Haut-parleurs"; T_OFF_MSG="Le son est sur la console."
    T_NOPAIR="Aucun écouteur n'est jumelé."; T_FORGET="Oublier ces écouteurs ?"; T_GONE="Écouteurs oubliés"; T_GONE_MSG="Pour les réutiliser : Rechercher des écouteurs."
    T_WIFI="Écran sans fil est actif.\n\nChoisissez d'abord « Écran de la console seulement » dans Écran sans fil."
    T_NOBT="Le Bluetooth de la console ne répond pas."; T_VOL="Volume :"; T_LOG="Journal"; T_EMPTY="Rien pour l'instant."
  else
    T_TITLE="Bluetooth headphones"; T_BACK="Back"; T_YES="Yes"; T_NO="No"; T_EXIT="EXIT"; T_NOW="Sound now:"
    T_SPK="console speakers"; T_LOST="headphones disconnected, sound on the console"
    T_M1="Console speakers (default)"; T_M2="Connect my headphones"; T_M3="Search for headphones"
    T_M4="Headphones volume"; T_M5="Forget headphones (unpair)"; T_M6="Show the log"
    T_WAIT="One moment..."; T_CONN="Connecting to"; T_SEARCHING="Put your headphones in pairing mode."
    T_FOUND="Headphones found. Choose yours:"; T_NONE="No headphones found.\nPut them in pairing mode and turn off Bluetooth on your phone."
    T_AGAIN="Search again"; T_KNOWN="paired"; T_WHICH="Which headphones?"
    T_OK="Headphones connected"; T_OK_MSG="The sound of the console now goes to"
    T_BAD="Could not connect"; T_BAD_MSG="The sound stays on the console.\n\nTake the headphones out of their case, turn off Bluetooth on your phone and try again. If they were paired with another device, put them back in pairing mode."
    T_OFF="Speakers"; T_OFF_MSG="The sound is on the console."
    T_NOPAIR="No headphones are paired."; T_FORGET="Forget these headphones?"; T_GONE="Headphones forgotten"; T_GONE_MSG="To use them again: Search for headphones."
    T_WIFI="Wireless display is on.\n\nFirst choose 'Console screen only' in Wireless display."
    T_NOBT="The Bluetooth of the console does not answer."; T_VOL="Volume:"; T_LOG="Log"; T_EMPTY="Nothing yet."
  fi
  D=(dialog --backtitle "$T_TITLE")
}
say() {                                      # height worked out here: dialog's own guess hides short texts
  local n; n=$(printf '%b\n' "$2" | fold -s -w 56 | wc -l)
  "${D[@]}" --title "$1" --msgbox "$2" $((n + 5)) 62
}
wait_() { "${D[@]}" --infobox "$1" 5 62; }

# choose <title> <text> <default> <tag> <item>... : answer in C, 1 = Back.
# A lone Esc (arrow keys of the joypad sent too fast) shows the menu again;
# four in a row, each within 2 s, leave it.
choose() {
  local title=$1 text=$2 def=$3 rc t esc_t=0 esc_n=0; shift 3
  while true; do
    C=$("${D[@]}" --title "$title" --cancel-label "$T_BACK" --default-item "$def" --menu "$text" 17 66 8 "$@" 3>&1 1>&2 2>&3); rc=$?
    case $rc in 0) return 0;; 1) return 1;; esac
    t=$SECONDS; [ $((t - esc_t)) -gt 2 ] && esc_n=0
    esc_t=$t; esc_n=$((esc_n + 1)); [ $esc_n -ge 4 ] && return 1
  done
}
# pick <address>... : one of the known headphones, answer in PICK
pick() {
  local a=("$@") items=() i; PICK=
  [ ${#a[@]} -eq 1 ] && { PICK=${a[0]}; return 0; }
  for i in "${!a[@]}"; do items+=($((i + 1)) "$(name "${a[$i]}")"); done
  choose "$T_TITLE" "$T_WHICH" 1 "${items[@]}" || return 1
  PICK=${a[$((C - 1))]}
}
do_connect() {
  local n; n=$(name "$1"); wait_ "$T_CONN $n..."
  if connect "$1"; then say "$T_OK" "$T_OK_MSG $n."; else say "$T_BAD" "$T_BAD_MSG"; fi
}
search() {
  local i m d n a items
  while true; do
    { [ -n "$SCAN" ] && kill -0 "$SCAN" 2>/dev/null; } || scan_start
    for ((i = 0; i <= SEARCH; i++)); do echo $((i * 100 / SEARCH)); sleep 1; done |
      "${D[@]}" --title "$T_M3" --gauge "$T_SEARCHING" 8 62 0
    a=(); items=()
    for m in $(macs); do
      d=$(info "$m"); is_audio "$d" || continue
      n=$(name "$m")
      if grep -q 'Paired: yes' <<<"$d"; then
        grep -qE 'RSSI|Connected: yes' <<<"$d" || continue         # known but not here
        n="$n ($T_KNOWN)"
      fi
      a+=("$m"); items+=("${#a[@]}" "$n")
    done
    if [ ${#a[@]} -eq 0 ]; then
      choose "$T_M3" "$T_NONE" R R "$T_AGAIN" || break
      scan_stop; continue
    fi
    choose "$T_M3" "$T_FOUND" 1 "${items[@]}" R "$T_AGAIN" || break
    [ "$C" = R ] && { scan_stop; continue; }
    # the search goes on until here: BlueZ forgets unpaired devices soon after it stops
    m=${a[$((C - 1))]}; scan_stop; do_connect "$m"; return
  done
  scan_stop
}
menu() {
  local now m n last=1 l
  texts
  if ! bt_ready; then say "$T_TITLE" "$T_NOBT"; return; fi
  while true; do
    now=$T_SPK
    if [ -f "$STATE" ]; then
      m=$(cat "$STATE"); if [ -n "$(sink "$m")" ]; then now="$(name "$m") ($VOLUME %)"; else now=$T_LOST; fi
    fi
    choose "$T_TITLE" "$T_NOW $now" "$last" 1 "$T_M1" 2 "$T_M2" 3 "$T_M3" 4 "$T_M4" 5 "$T_M5" 6 "$T_M6" || return
    last=$C
    case $C in 2|3) wireless && { say "$T_TITLE" "$T_WIFI"; continue; };; esac
    case $C in
      1) wait_ "$T_WAIT"; [ -f "$STATE" ] && set_off; say "$T_OFF" "$T_OFF_MSG";;
      2) wait_ "$T_WAIT"; l=($(paired))
         if [ ${#l[@]} -eq 0 ]; then search; else pick "${l[@]}" && do_connect "$PICK"; fi;;
      3) search;;
      4) choose "$T_M4" "$T_VOL $VOLUME %" "$VOLUME" 10 % 20 % 30 % 40 % 50 % 60 % 70 % 80 % 90 % 100 % || continue
         VOLUME=$C; setting VOLUME "$C"
         [ -f "$STATE" ] && n=$(sink "$(cat "$STATE")") && [ -n "$n" ] && pactl set-sink-volume "$n" "$C%";;
      5) wait_ "$T_WAIT"; l=($(paired))
         [ ${#l[@]} -eq 0 ] && { say "$T_M5" "$T_NOPAIR"; continue; }
         pick "${l[@]}" || continue
         "${D[@]}" --title "$T_FORGET" --yes-label "$T_YES" --no-label "$T_NO" --defaultno --yesno "$(name "$PICK")" 7 62 || continue
         [ "$(cat "$STATE" 2>/dev/null)" = "$PICK" ] && set_off
         bt remove "$PICK" >>"$LOG"; [ "$LAST" = "$PICK" ] && setting LAST ""
         say "$T_GONE" "$T_GONE_MSG";;
      6) if [ -s "$LOG" ]; then
           tail -n 200 "$LOG" > "$LOG.txt"; "${D[@]}" --title "$T_LOG" --exit-label "$T_EXIT" --textbox "$LOG.txt" 20 76
         else say "$T_LOG" "$T_EMPTY"; fi;;
    esac
  done
}

case "${1:-menu}" in
  menu) menu; clear;;
  on) wireless && { echo "Wireless display is on"; exit 1; }
      bt_ready || { echo "no Bluetooth"; exit 1; }
      m=${2:-$LAST}; [ -n "$m" ] || m=$(paired | head -1)
      connect "$m" && echo "headphones: $(name "$m")" || { echo "failed, see $LOG"; exit 1; };;
  off) [ -f "$STATE" ] && set_off; echo "console speakers";;
  status) if [ -f "$STATE" ]; then echo "headphones: $(name "$(cat "$STATE")")"; else echo "console speakers"; fi;;
  _boot) # the console always starts on its own sound, even after a power cut
      rm -f "/dev/shm/bluetooth-headphones.${uid:?}"
      if [ "$AUDIO" = ondemand ] && ! wireless; then default_sound; levels_back; fi; exit 0;;
  *) echo "usage: $0 [on [address]|off|status]"; exit 1;;
esac
