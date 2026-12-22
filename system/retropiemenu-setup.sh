#!/bin/bash
# RetroPie menu launcher, shared by wireless-display, bluetooth-headphones and background-music.
#
#   bash retropiemenu-setup.sh          install it and point es_systems.cfg to it
#   bash retropiemenu-setup.sh --bgm    same, and drop the music extensions of IMP (background-music)
#   bash retropiemenu-setup.sh remove   put things back once neither part is installed
#
# Why: the stock RetroPie menu runs its entries with "sudo retropie_packages.sh".
# On Debian Trixie sudo uses a pseudo-terminal (Defaults use_pty): arrow keys
# sent quickly by the joypad can reach dialog cut in two, and a menu closes.
# The launcher runs Wireless display like runcommand does, without sudo.
#
# If IMP's own launcher is there (and background-music is not being installed),
# it is kept and only patched: Wireless display is added to its joypad list.
# Run as the RetroPie user, without sudo.
set -uo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
ALL=/opt/retropie/configs/all
ESD="$ALL/emulationstation"
LAUNCH="$ALL/retropiemenu.sh"
STOCK="sudo $HOME/RetroPie-Setup/retropie_packages.sh retropiemenu launch %ROM% &lt;/dev/tty &gt;/dev/tty"

ok()   { printf '   OK    %s\n' "$*"; }
warn() { printf '   WARN  %s\n' "$*"; }

# es_systems.cfg read by EmulationStation: the user copy when there is one
es_systems() { [ -f "$ESD/es_systems.cfg" ] && echo "$ESD/es_systems.cfg" || echo /etc/emulationstation/es_systems.cfg; }

# es_restore: the "retropie" system as it was before es_command first changed it
es_restore() {
  local f; f=$(es_systems)
  [ -f "$f.before-retropiemenu" ] || return 1
  sudo python3 - "$f" <<'PY2' || return 1
import re, sys
path = sys.argv[1]
def block(text):
    for m in re.finditer(r'<system>.*?</system>', text, flags=re.S):
        if re.search(r'<name>\s*retropie\s*</name>', m.group(0)):
            return m
old = block(open(path + '.before-retropiemenu', encoding='utf-8').read())
text = open(path, encoding='utf-8').read(); cur = block(text)
if not old or not cur:
    sys.exit(1)
open(path, 'w', encoding='utf-8').write(text[:cur.start()] + old.group(0) + text[cur.end():])
PY2
  sudo rm -f "$f.before-retropiemenu"
}

# es_command <command> [nomusic]: command of the "retropie" system (and its extensions)
es_command() {
  local f; f=$(es_systems)
  [ -f "$f" ] || { warn "no $f"; return 1; }
  sudo python3 - "$f" "$1" "${2:-}" <<'PY'
import re, sys
path, cmd, nomusic = sys.argv[1:4]
text = open(path, encoding='utf-8').read()
found = False
def fix(m):
    global found
    b = m.group(0)
    if not re.search(r'<name>\s*retropie\s*</name>', b):
        return b
    found = True
    b = re.sub(r'<command>.*?</command>', lambda _: '<command>' + cmd + '</command>', b, count=1, flags=re.S)
    def ext(e):
        keep = e.group(1).split()
        if nomusic:
            keep = [x for x in keep if x.lower() not in ('.mp3', '.pls', '.m3u')]
        for x in ('.rp', '.sh'):
            if x not in keep:
                keep.append(x)
        return '<extension>' + ' '.join(keep) + '</extension>'
    return re.sub(r'<extension>(.*?)</extension>', ext, b, count=1, flags=re.S)
new = re.sub(r'<system>.*?</system>', fix, text, flags=re.S)
if not found:
    sys.exit('no <system> named retropie in ' + path)
if new != text:                        # backup once, and only when something changes
    import os, shutil
    if not os.path.exists(path + '.before-retropiemenu'):
        shutil.copy2(path, path + '.before-retropiemenu')
    open(path, 'w', encoding='utf-8').write(new)
PY
}

is_imp() { grep -qs 'Integrated Media Player' "$LAUNCH" && grep -qs 'for joyscript in' "$LAUNCH"; }

case "${1:-}" in
  ""|--bgm)
    if [ "${1:-}" != --bgm ] && is_imp; then
      # IMP's launcher: add Wireless display to the menus it starts with joy2key, without sudo
      grep -q 'wireless-display\.sh; do' "$LAUNCH" || \
        sed -i '/^for joyscript in /,/; do$/s/; do$/ wireless-display.sh; do/' "$LAUNCH"
      sed -i 's|\$joy2key start &$|$joy2key start >/dev/null 2>\&1 \&|' "$LAUNCH"
      if grep -q 'wireless-display\.sh; do' "$LAUNCH" && bash -n "$LAUNCH"; then ok "IMP's menu launcher: Wireless display opens without sudo"
      else warn "could not patch IMP's launcher $LAUNCH"; fi
      exit 0
    fi
    [ -f "$SRC/retropiemenu.sh" ] || { warn "retropiemenu.sh is missing next to $0"; exit 1; }
    if [ -f "$LAUNCH" ] && ! cmp -s "$LAUNCH" "$SRC/retropiemenu.sh" && [ ! -f "$LAUNCH.before-handheld" ] \
       && [ ! -f "$LAUNCH.before-background-music" ]; then
      cp -p "$LAUNCH" "$LAUNCH.before-handheld"; fi
    install -m 755 "$SRC/retropiemenu.sh" "$LAUNCH"
    if es_command "bash $LAUNCH %ROM%" ${1:+nomusic}; then ok "RetroPie menu launcher: $LAUNCH ($(es_systems))"
    else warn "es_systems.cfg not changed: $(es_systems)"; exit 1; fi;;
  remove)
    if [ -d /opt/retropie/supplementary/wireless-display ] || [ -d /opt/retropie/supplementary/bluetooth-headphones ] || [ -d /opt/retropie/configs/imp/bgm ]; then
      ok "RetroPie menu launcher kept: still used"; exit 0; fi
    is_imp && exit 0                    # IMP's launcher, only patched: nothing to undo
    es_restore && ok "RetroPie menu entry of es_systems.cfg put back as it was"
    for b in "$LAUNCH.before-handheld" "$LAUNCH.before-background-music"; do
      [ -f "$b" ] && { mv -f "$b" "$LAUNCH"; ok "previous $LAUNCH put back"; exit 0; }
    done
    rm -f "$LAUNCH"
    grep -qs "retropiemenu.sh %ROM%" "$(es_systems)" && es_command "$STOCK" && ok "RetroPie menu launches the stock way again";;
  *) sed -n '4,6p' "$0"; exit 1;;
esac
exit 0
