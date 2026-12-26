#!/bin/bash
# Background music for EmulationStation (part of Pi5_Handheld_system/background-music)
# bgm-ctl.sh play | pause | jeu <rom> | retour | precedente | suivante | pauseman
#            | volume <10-100> | fondu <dixièmes de seconde> | onoff | stop
B=/opt/retropie/configs/imp/bgm
CTRL=BGM
# card that holds the BGM volume (written in ~/.asoundrc by bgm-asound.sh)
CARD=$(cat ~/.asoundrc ~/.asoundrc.alsa-direct 2>/dev/null | awk '/^pcm\.bgmvol/{f=1} f && $1=="card"{print $2; exit}'); CARD=${CARD:-0}
S=/dev/shm
ES='emulationstation/emulationstation( |$)'    # the EmulationStation program itself
TOK=$S/bgm.token; ETAT=$S/bgm.etat; VUE=$S/bgm.vue; P=$S/bgm.p
FIFO=$S/bgm.fifo; PID=$S/bgm.pid; MAN=$S/bgm.manuel; JEU=$S/bgm.jeu; CMD=$S/bgm.cmd
tok="$$.$RANDOM"; echo "$tok" > "$TOK"
reglage() { local v; v=$(cat "$B/$1" 2>/dev/null); [[ $v =~ ^[0-9]+$ ]] && echo "$v" || echo "$2"; }
DUREE=$(reglage fondu 20)                  # durée des fondus, en dixièmes de seconde
COURT=$(( DUREE < 5 ? DUREE : 5 ))         # fondu rapide (lancement d'un jeu, changement de pièce)
actif()   { [ "$(cat "$TOK" 2>/dev/null)" = "$tok" ]; }
lire()    { amixer -M -c $CARD sget $CTRL 2>/dev/null | grep -om1 '[0-9]*%' | tr -d %; }
regler()  { amixer -M -q -c $CARD sset $CTRL "$1%" 2>/dev/null; }
fondu()   { # $1 cible (%), $2 durée (dixièmes de s), en 20 pas
  local v pas delai
  v=$(lire); [ -z "$v" ] && v=0
  if [ "$2" -le 0 ]; then regler "$1"; return; fi
  delai=$(printf '0.%03d' $(( $2 * 5 )))
  pas=$(( ( (v > $1 ? v - $1 : $1 - v) + 19 ) / 20 )); [ "$pas" -lt 1 ] && pas=1
  while [ "$v" -ne "$1" ]; do
    actif || exit 0
    if [ "$v" -lt "$1" ]; then v=$((v+pas)); [ "$v" -gt "$1" ] && v=$1
    else v=$((v-pas)); [ "$v" -lt "$1" ] && v=$1; fi
    regler "$v"; sleep "$delai"
  done
}
lecteur() { [ -p "$FIFO" ] && kill -0 "$(cat "$PID" 2>/dev/null)" 2>/dev/null; }
cmd()     { lecteur && timeout 1 bash -c 'printf "%s\n" "$1" > "$2"' _ "$1" "$FIFO"; }
etat_p()  { cat "$P" 2>/dev/null; }
en_pause(){ [ "$(etat_p)" = 2 ] && { echo 1 > "$P"; cmd PAUSE; }; }
reprise() { [ "$(etat_p)" = 1 ] && { echo 2 > "$P"; cmd PAUSE; }; }
arret()   { echo stop > "$ETAT"; cmd QUIT; sleep 0.3
            kill "$(cat "$PID" 2>/dev/null)" 2>/dev/null; pkill -f 'mpg123 -o alsa -R -a bgm'
            # mpg123 -R waits on its input and lets a plain kill wait: make sure it ends
            sleep 0.3; pkill -9 -f 'mpg123 -o alsa -R -a bgm'; pkill -f "$B/bgm-player.sh"
            rm -f "$FIFO" "$P" "$PID" "$CMD"; }
echo "$(date +%T) $*" >> $S/bgm.log
case "$1" in
  play)
    pgrep -f "$ES" >/dev/null || exit 0           # no music without EmulationStation
    [ -f "$B/off" ] && exit 0
    [ -f "$MAN" ] && exit 0                       # pause manuelle (R3) : on reste en pause
    grep -q 'pcm.bgm' ~/.asoundrc 2>/dev/null || exit 0
    [ -n "$(lire)" ] || aplay -q -D bgm -t raw -f S16_LE -r 48000 -c 2 -s 64 /dev/zero 2>/dev/null
    echo play > "$ETAT"
    if ! lecteur; then regler 0; setsid -f "$B/bgm-player.sh" </dev/null >/dev/null 2>&1; sleep 0.5
    else reprise; fi
    fondu 100 "$DUREE"
    actif && reprise ;;
  pause)
    echo pause > "$ETAT"
    lecteur || exit 0
    fondu 0 "$DUREE"
    actif && [ "$(cat "$ETAT")" = pause ] && en_pause ;;
  pauseman)
    [ -f "$B/off" ] && exit 0
    if [ -f "$MAN" ]; then rm -f "$MAN"; exec "$0" play
    else touch "$MAN"; exec "$0" pause; fi ;;
  jeu)
    touch "$JEU"
    case "$2" in */retropiemenu/imp/*) exit 0 ;; esac
    lecteur || exit 0
    fondu 0 "$COURT"
    case "$2" in
      */retropiemenu/*) arret ;;
      *) echo pause > "$ETAT"; en_pause ;;
    esac ;;
  retour)
    rm -f "$JEU"
    v=; [ -f "$VUE" ] && read -r v < "$VUE"
    [ "$v" = play ] && exec "$0" play ;;
  precedente|suivante)
    [ -f "$B/off" ] && exit 0
    lecteur || exit 0
    rm -f "$MAN"
    fondu 0 "$COURT"
    [ "$1" = precedente ] && echo prev > "$CMD"
    echo play > "$ETAT"
    cmd STOP; sleep 0.4
    fondu 100 "$DUREE"
    actif && reprise ;;
  volume)
    [[ $2 =~ ^[0-9]+$ ]] || exit 1
    echo "$2" > "$B/volume"
    cmd "VOLUME $2" ;;
  fondu)
    [[ $2 =~ ^[0-9]+$ ]] || exit 1
    echo "$2" > "$B/fondu" ;;
  onoff)
    rm -f "$MAN"
    if [ -f "$B/off" ]; then rm -f "$B/off"; echo on; [ -f "$JEU" ] || exec "$0" retour
    else touch "$B/off"; fondu 0 "$COURT"; arret; echo off; fi ;;
  stop)
    arret ;;
esac
exit 0
