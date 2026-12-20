#!/bin/bash
# =============================================================================
# EmulationStation in French (or another language) - installer
#
#   bash install.sh            install or update, interface in French
#   bash install.sh remove     back to the English-only EmulationStation
#   bash install.sh status     show what is installed, change nothing
#   ES_LANG=en bash install.sh install, but keep the interface in English
#
# Adds a LANGUAGE choice at the top of Main menu > UI settings. The texts come
# from ~/.emulationstation/lang/<code>.ini files: the menus, the help bar, the
# game list labels and the RetroPie menu entries (Wireless display and
# Background Music included). English needs no file and stays exactly as it was.
#
# Language files use the format of ES-X by Renetrox
# (https://github.com/Renetrox/EmulationStation-X): its other files (de, es,
# it, pt...) can be dropped in the same folder and appear in the list.
#
# What it does:
#   1. copies fr.ini into ~/.emulationstation/lang/
#   2. keeps a copy of the current EmulationStation (once, never overwritten)
#   3. rebuilds EmulationStation from RetroPie-Setup with es-language.patch,
#      plus ../carousel-videos/cygnus-video.patch if the carousel videos are
#      installed, about 15 minutes on a Pi 5
#   4. writes the Background Music entries of the RetroPie menu in English,
#      so that EmulationStation can translate them, and selects the language
#
# Needs: RetroPie on Raspberry Pi OS / Debian Trixie. Made on a Pi 5.
# Run it as the RetroPie user (pi), from SSH, without sudo, EmulationStation closed.
# =============================================================================
set -uo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
PATCH="$SRC/es-language.patch"
VIDEO_PATCH="$SRC/../carousel-videos/cygnus-video.patch"
ES_LANG="${ES_LANG:-fr}"
RPS="$HOME/RetroPie-Setup"
ESD=/opt/retropie/supplementary/emulationstation
BUILD="$RPS/tmp/build/emulationstation"
ESCFG=/opt/retropie/configs/all/emulationstation
SETTINGS="$ESCFG/es_settings.cfg"
LANGDIR="$ESCFG/lang"
MARK="$ESCFG/.language-patch"          # tells carousel-videos/install.sh to keep the patch
BGM=/opt/retropie/configs/imp/bgm
MENU="$HOME/RetroPie/retropiemenu"
GL="$ESCFG/gamelists/retropie/gamelist.xml"
BACKUP="$ESD.before-language"
ES='emulationstation/emulationstation( |$)'

say()  { printf '\n== %s\n' "$*"; }
ok()   { printf '   OK    %s\n' "$*"; }
warn() { printf '   WARN  %s\n' "$*"; }
die()  { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

has_lang()  { [ -x "$1/emulationstation" ] && grep -qa 'es-language-patch-1' "$1/emulationstation"; }
has_video() { [ -x "$1/emulationstation" ] && grep -qa videoplaylist "$1/emulationstation"; }
es_closed() { ! pgrep -f "$ES" >/dev/null; }

# Read or write Language in es_settings.cfg
lang_get() { sed -n 's/.*name="Language" value="\([^"]*\)".*/\1/p' "$SETTINGS" 2>/dev/null | head -1; }
lang_set() {
  [ -f "$SETTINGS" ] || printf '<?xml version="1.0"?>\n' > "$SETTINGS"
  if grep -q 'name="Language"' "$SETTINGS"; then
    sed -i "s|<string name=\"Language\" value=\"[^\"]*\" */>|<string name=\"Language\" value=\"$1\" />|" "$SETTINGS"
  else
    echo "<string name=\"Language\" value=\"$1\" />" >> "$SETTINGS"
  fi
}

# Background Music entries in English (EmulationStation translates them), unless BGM_LANG forced one
bgm_entries_english() {
  [ -f "$BGM/gamelist-bgm.py" ] || return 0
  [ -s "$BGM/langue" ] && { ok "Background Music: language forced to $(cat "$BGM/langue") at its install, left as it is"; return 0; }
  local g
  for g in "$GL" "$MENU/gamelist.xml"; do
    [ -f "$g" ] && python3 "$BGM/gamelist-bgm.py" --lang en "$g" >/dev/null && ok "Background Music entries in English: $g"
  done
}

# build <with video patch: yes|no> : fresh sources, patches, build, install
build() {
  say "Packages to build EmulationStation"
  if ! dpkg-query -W -f='${db:Status-Status}' libcurl4-openssl-dev 2>/dev/null | grep -qx installed; then
    sudo apt-get install -y -q libcurl4-openssl-dev >/dev/null 2>&1 \
      || sudo apt-get install -y -q -t trixie-backports libcurl4-openssl-dev >/dev/null 2>&1 \
      || die "could not install libcurl4-openssl-dev (apt-get install libcurl4-openssl-dev)"
  fi
  sudo "$RPS/retropie_packages.sh" emulationstation depends >/dev/null 2>&1 || warn "RetroPie-Setup 'depends' reported a problem, continuing"
  sudo apt-get install -y -q libvlc-dev libfreetype-dev libfreeimage-dev libsdl2-dev rapidjson-dev libasound2-dev cmake >/dev/null 2>&1 \
    || die "could not install the build packages (libvlc-dev libfreetype-dev libfreeimage-dev libsdl2-dev rapidjson-dev libasound2-dev cmake)"
  ok "build packages"

  say "EmulationStation $( [ "$1" = yes ] && echo "with the language and carousel video patches" || echo "with the language patch") (about 15 minutes)"
  sudo rm -rf "$BUILD"
  sudo "$RPS/retropie_packages.sh" emulationstation sources >/dev/null 2>&1 || die "RetroPie-Setup could not download the sources"
  [ -d "$BUILD/.git" ] || die "no sources in $BUILD"
  local v; v=$(git -C "$BUILD" log -1 --format=%h 2>/dev/null)
  if [ "$1" = yes ]; then
    sudo git -C "$BUILD" apply --check "$VIDEO_PATCH" 2>/dev/null || die "cygnus-video.patch does not fit this EmulationStation version ($v), nothing was changed"
    sudo git -C "$BUILD" apply "$VIDEO_PATCH" || die "git apply cygnus-video.patch failed, nothing was changed"
    ok "carousel video patch applied"
  fi
  sudo git -C "$BUILD" apply --check "$PATCH" 2>/dev/null || die "es-language.patch does not fit this EmulationStation version ($v), nothing was changed"
  sudo git -C "$BUILD" apply "$PATCH" || die "git apply es-language.patch failed, nothing was changed"
  ok "language patch applied"
  sudo "$RPS/retropie_packages.sh" emulationstation build > /tmp/language-build.log 2>&1
  has_lang "$BUILD" || die "the build failed, nothing was changed. Log: /tmp/language-build.log"
  ok "built"

  es_closed || die "EmulationStation was started during the build: quit it and run this again"
  sudo "$RPS/retropie_packages.sh" emulationstation install >/dev/null 2>&1
  if ! has_lang "$ESD"; then
    if [ -d "$BACKUP" ] && [ -x "$BACKUP/emulationstation" ]; then
      sudo rm -rf "$ESD"; sudo cp -a "$BACKUP" "$ESD"
      die "install failed: the previous EmulationStation was put back"
    fi
    die "install failed: run 'sudo $RPS/retropie_packages.sh emulationstation' to reinstall it"
  fi
  ok "installed in $ESD"
  sudo "$RPS/retropie_packages.sh" emulationstation clean >/dev/null 2>&1 && ok "build folder removed"
}

[ "$(id -u)" -ne 0 ] || die "run it as the RetroPie user, without sudo"
[ -d /opt/retropie/configs/all ] || die "RetroPie is not installed"

# ------------------------------------------------------------------- status
if [ "${1:-}" = status ]; then
  say "EmulationStation language"
  if has_lang "$ESD"; then ok "EmulationStation: with the language patch"; else ok "EmulationStation: English only (no language patch)"; fi
  if has_video "$ESD"; then ok "carousel video patch: yes"; else ok "carousel video patch: no"; fi
  [ -d "$BACKUP" ] && ok "copy of the previous EmulationStation: $BACKUP" || warn "no copy of the previous EmulationStation"
  ok "language files: $(ls "$LANGDIR"/*.ini 2>/dev/null | xargs -r -n1 basename | tr '\n' ' ')"
  ok "language in use: $(lang_get) (empty = English)"
  exit 0
fi

# ------------------------------------------------------------------- remove
if [ "${1:-}" = remove ]; then
  es_closed || die "quit EmulationStation first (Start, Quit)"
  sudo true || die "sudo is needed"
  rm -f "$MARK"
  say "Back to an English-only EmulationStation"
  if ! has_lang "$ESD"; then
    ok "already without the language patch"
  elif [ -d "$BACKUP" ] && ! has_lang "$BACKUP" && [ "$(has_video "$BACKUP" && echo y)" = "$(has_video "$ESD" && echo y)" ]; then
    sudo rm -rf "$ESD" && sudo cp -a "$BACKUP" "$ESD" || die "could not copy $BACKUP back"
    ok "restored from $BACKUP (the copy is kept)"
  elif has_video "$ESD"; then
    [ -f "$VIDEO_PATCH" ] || die "the carousel videos need $VIDEO_PATCH: clone the whole repository"
    [ -x "$RPS/retropie_packages.sh" ] || die "RetroPie-Setup not found in $RPS"
    warn "rebuilding with the carousel video patch only"
    # build() always adds the language patch: do it by hand here
    sudo rm -rf "$BUILD"
    sudo "$RPS/retropie_packages.sh" emulationstation sources >/dev/null 2>&1 || die "RetroPie-Setup could not download the sources"
    sudo git -C "$BUILD" apply "$VIDEO_PATCH" || die "git apply cygnus-video.patch failed"
    sudo "$RPS/retropie_packages.sh" emulationstation build > /tmp/language-build.log 2>&1
    has_video "$BUILD" || die "the build failed. Log: /tmp/language-build.log"
    sudo "$RPS/retropie_packages.sh" emulationstation install >/dev/null 2>&1
    sudo "$RPS/retropie_packages.sh" emulationstation clean >/dev/null 2>&1
  else
    warn "reinstalling the standard EmulationStation with RetroPie-Setup"
    sudo "$RPS/retropie_packages.sh" emulationstation || die "RetroPie-Setup could not reinstall EmulationStation"
  fi
  has_lang "$ESD" && die "EmulationStation still has the language patch, see the messages above"
  [ -n "$(lang_get)" ] && lang_set en && ok "language setting back to English"
  rm -f "$LANGDIR/fr.ini" && ok "removed $LANGDIR/fr.ini (other language files are kept)"
  echo "   The RetroPie menu entries stay in English. Background Music in French again:"
  echo "   BGM_LANG=fr bash $SRC/../background-music/install.sh"
  ok "done: start EmulationStation"
  exit 0
fi

[ -z "${1:-}" ] || die "usage: bash install.sh [remove|status]"

# ------------------------------------------------------------------- checks
[ -f "$PATCH" ] || die "es-language.patch is missing next to install.sh"
[[ "$ES_LANG" =~ ^[A-Za-z0-9_-]{1,16}$ ]] || die "ES_LANG must be a language code such as fr or en"
[ "$ES_LANG" = en ] || [ -f "$SRC/$ES_LANG.ini" ] || [ -f "$LANGDIR/$ES_LANG.ini" ] || die "no $ES_LANG.ini next to install.sh or in $LANGDIR"
[ -x "$RPS/retropie_packages.sh" ] || die "RetroPie-Setup not found in $RPS"
[ -x "$ESD/emulationstation" ] || die "EmulationStation is not installed in $ESD"
es_closed || die "quit EmulationStation first (Start, Quit)"
sudo true || die "sudo is needed"
command -v git >/dev/null || die "git is missing: sudo apt install git"

# -------------------------------------------------------------------- files
say "Language files"
mkdir -p "$LANGDIR" || die "cannot create $LANGDIR"
for f in "$SRC"/*.ini; do
  [ -f "$f" ] || continue
  install -m 644 "$f" "$LANGDIR/" && ok "$LANGDIR/$(basename "$f")"
done
echo "es-language-patch-1" > "$MARK"

# ------------------------------------------------------------------- backup
say "Copy of the current EmulationStation"
if [ -d "$BACKUP" ]; then
  ok "already there: $BACKUP"
elif has_lang "$ESD"; then
  warn "the installed EmulationStation already has the patch and no copy exists"
else
  sudo cp -a "$ESD" "$BACKUP" || die "could not copy $ESD"
  ok "$BACKUP ($(du -sh "$BACKUP" | cut -f1))"
fi

# -------------------------------------------------------------------- build
VIDEO=no
if has_video "$ESD"; then
  [ -f "$VIDEO_PATCH" ] || die "the carousel videos are installed but $VIDEO_PATCH is missing: clone the whole repository"
  VIDEO=yes
fi
if has_lang "$ESD" && cmp -s "$PATCH" "$ESCFG/.language-patch.applied" 2>/dev/null; then
  say "EmulationStation"
  ok "already built with this patch, nothing to rebuild"
else
  build "$VIDEO"
  cp "$PATCH" "$ESCFG/.language-patch.applied"
fi

# --------------------------------------------------------------- RetroPie menu
say "RetroPie menu"
bgm_entries_english

# ----------------------------------------------------------------- language
say "Language"
if [ "$ES_LANG" = en ]; then
  ok "interface kept in English: choose it in Main menu > UI settings > Language"
else
  lang_set "$ES_LANG" && ok "interface language: $ES_LANG"
fi

say "Done"
echo "   Start EmulationStation. The language is chosen in Main menu > UI settings > Language."
echo "   To go back: bash $SRC/install.sh remove"
