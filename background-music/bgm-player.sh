#!/bin/bash
# Lecteur de musique de fond : Side-A mélangé, en boucle.
# mpg123 tourne en mode télécommande (-R) : la pause garde la position exacte.
B=/opt/retropie/configs/imp/bgm
A="$HOME/RetroPie/retropiemenu/imp/music/bgm/A-SIDE"
S=/dev/shm
ETAT=$S/bgm.etat; P=$S/bgm.p; FIFO=$S/bgm.fifo; PID=$S/bgm.pid; CMD=$S/bgm.cmd
grep -q 'pcm.bgm' ~/.asoundrc 2>/dev/null || exit 0
# One player only: two views shown at the same moment (start of EmulationStation) could
# start two, and the second one, out of reach of pause/stop, kept playing in game lists.
exec 8>"$S/bgm.lock"; flock -n 8 || exit 0
echo $$ > "$PID"
# EmulationStation sends "quit" only when it is closed from its own menu. Closed any other
# way (window, F4, Ctrl+C in a terminal, crash), the music would go on: stop it here.
ES='emulationstation/emulationstation( |$)'
( absent=0
  while kill -0 $$ 2>/dev/null; do
    if pgrep -f "$ES" >/dev/null; then absent=0; else absent=$((absent + 1)); fi
    if [ $absent -ge 2 ]; then rm -f "$S/bgm.vue"; "$B/bgm-ctl.sh" stop; break; fi
    sleep 2
  done ) </dev/null >/dev/null 2>&1 8>&- &
rm -f "$FIFO"; mkfifo "$FIFO"; exec 3<>"$FIFO"
L=(); i=0; dernier=
melanger() {
  mapfile -t L < <(find -L "$A" -maxdepth 1 -type f -iname '*.mp3' | shuf)
  if [ ${#L[@]} -gt 1 ] && [ "${L[0]}" = "$dernier" ]; then L=("${L[@]:1}" "${L[0]}"); fi
  i=0
}
suivante() {
  [ "$(cat $ETAT 2>/dev/null)" = stop ] && { echo QUIT >&3; return; }
  if [ "$(cat $CMD 2>/dev/null)" = prev ]; then       # pièce précédente
    rm -f "$CMD"; i=$((i-2)); [ $i -lt 0 ] && i=0
  fi
  [ $i -ge ${#L[@]} ] && melanger
  while [ ${#L[@]} -eq 0 ]; do sleep 10; melanger; done
  vol=$(cat $B/volume 2>/dev/null); [[ $vol =~ ^[0-9]+$ ]] || vol=50
  echo "VOLUME $vol" >&3
  dernier=${L[$i]}; i=$((i+1))
  if [ "$(cat $ETAT 2>/dev/null)" = pause ]; then
    echo 1 > "$P"; echo "LOADPAUSED $dernier" >&3
  else
    echo 2 > "$P"; echo "LOAD $dernier" >&3
  fi
}
mpg123 -o alsa -R -a bgm <&3 2>/dev/null 8>&- | while IFS= read -r l; do
  case "$l" in
    "@R MPG123"*) echo SILENCE >&3; suivante ;;
    "@P 0"*)      suivante ;;
    "@P 1"*)      echo 1 > "$P" ;;
    "@P 2"*)      echo 2 > "$P" ;;
    "@E "*)       sleep 1 ;;
  esac
done
rm -f "$FIFO" "$P" "$PID"
