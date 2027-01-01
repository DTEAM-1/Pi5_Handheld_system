#!/bin/bash
# =============================================================================
# Live game videos in the EmulationStation system carousel - installer
#
#   bash install.sh            install or update
#   bash install.sh theme      only refresh the theme copy from cygnus-blue-flames
#                              (new systems, icons), no EmulationStation rebuild
#   bash install.sh remove     go back to the original EmulationStation and theme
#   bash install.sh status     show what is installed, change nothing
#
# In the system carousel, the videos of the system's own games play one after
# another, full screen and semi-transparent over the cygnus-blue-flames
# background, silent, with a 2-second crossfade. The best rated games come back
# more often. Also in the Favorites, Last Played and All Games collections.
#
# What it does:
#   1. keeps a copy of the current EmulationStation (once, never overwritten)
#   2. rebuilds EmulationStation from RetroPie-Setup with cygnus-video.patch
#      (adds the "videoplaylist" theme element), about 15 minutes on a Pi 5
#   3. updates cygnus-blue-flames (git pull) and makes a fresh copy of it,
#      cygnus-bleu-flammes-video, with the playlist added, and selects it
# The copy is made again at each run, so it always has the systems of the
# original; the settings of its <videoplaylist> block are kept.
#
# Needs: RetroPie on Raspberry Pi OS / Debian Trixie. Made on a Pi 5.
# Run it as the RetroPie user (pi), from SSH, without sudo, EmulationStation closed.
# =============================================================================
set -uo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
PATCH="$SRC/cygnus-video.patch"
RPS="$HOME/RetroPie-Setup"
ESD=/opt/retropie/supplementary/emulationstation
BUILD="$RPS/tmp/build/emulationstation"
ESCFG=/opt/retropie/configs/all/emulationstation
SETTINGS="$ESCFG/es_settings.cfg"
STATE="$ESCFG/.carousel-videos-previous-theme"
THEME_SRC_NAME=cygnus-blue-flames
THEME_REPO="https://github.com/DTEAM-1/cygnus-blue-flames"
THEME_NAME=cygnus-bleu-flammes-video
THEME="$HOME/.emulationstation/themes/$THEME_NAME"
MARK="$THEME/.carousel-videos"
ES='emulationstation/emulationstation( |$)'

say()  { printf '\n== %s\n' "$*"; }
ok()   { printf '   OK    %s\n' "$*"; }
warn() { printf '   WARN  %s\n' "$*"; }
die()  { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

# Copy of the original EmulationStation. An older name is reused if it is there.
BACKUP="$ESD.before-video"
[ -d "$ESD.bak-avant-video" ] && [ ! -d "$BACKUP" ] && BACKUP="$ESD.bak-avant-video"

es_patched() { [ -x "$1/emulationstation" ] && grep -q videoplaylist "$1/emulationstation"; }
es_closed()  { ! pgrep -f "$ES" >/dev/null; }

# Read or write ThemeSet in es_settings.cfg
theme_get() { sed -n 's/.*name="ThemeSet" value="\([^"]*\)".*/\1/p' "$SETTINGS" 2>/dev/null | head -1; }
theme_set() {
  [ -f "$SETTINGS" ] || { printf '<?xml version="1.0"?>\n' > "$SETTINGS"; }
  if grep -q 'name="ThemeSet"' "$SETTINGS"; then
    sed -i "s|<string name=\"ThemeSet\" value=\"[^\"]*\" */>|<string name=\"ThemeSet\" value=\"$1\" />|" "$SETTINGS"
  else
    echo "<string name=\"ThemeSet\" value=\"$1\" />" >> "$SETTINGS"
  fi
}

[ "$(id -u)" -ne 0 ] || die "run it as the RetroPie user, without sudo"
[ -d /opt/retropie/configs/all ] || die "RetroPie is not installed"

# ------------------------------------------------------------------- status
if [ "${1:-}" = status ]; then
  say "Live game videos in the carousel"
  if es_patched "$ESD"; then ok "EmulationStation: with the videoplaylist patch"; else ok "EmulationStation: standard (no videoplaylist)"; fi
  if [ -d "$BACKUP" ]; then ok "copy of the original EmulationStation: $BACKUP"; else warn "no copy of the original EmulationStation"; fi
  if [ -f "$MARK" ]; then ok "theme: $THEME"; else warn "theme $THEME_NAME not installed"; fi
  ok "theme in use: $(theme_get)"
  exit 0
fi

# ------------------------------------------------------------------- remove
if [ "${1:-}" = remove ]; then
  es_closed || die "quit EmulationStation first (Start, Quit)"
  sudo true || die "sudo is needed"
  say "Back to the original EmulationStation"
  if ! es_patched "$ESD"; then
    ok "already the standard EmulationStation"
  elif [ -d "$BACKUP" ] && [ -x "$BACKUP/emulationstation" ] && ! es_patched "$BACKUP"; then
    sudo rm -rf "$ESD" && sudo cp -a "$BACKUP" "$ESD" || die "could not copy $BACKUP back"
    ok "restored from $BACKUP (the copy is kept)"
  else
    warn "no copy of the original: reinstalling EmulationStation with RetroPie-Setup"
    sudo "$RPS/retropie_packages.sh" emulationstation || die "RetroPie-Setup could not reinstall EmulationStation"
  fi
  es_patched "$ESD" && die "EmulationStation still has the patch, see the messages above"
  if [ -f "$ESCFG/.language-patch" ] && ! grep -qa es-language-patch-1 "$ESD/emulationstation"; then
    warn "the interface language went with it: bash $SRC/../language/install.sh puts it back"; fi

  say "Theme"
  if [ "$(theme_get)" = "$THEME_NAME" ]; then
    prev="$THEME_SRC_NAME"; [ -s "$STATE" ] && prev="$(cat "$STATE")"
    theme_set "$prev" && ok "theme in use: $prev"
  fi
  rm -f "$STATE"
  if [ -f "$MARK" ]; then rm -rf "$THEME" && ok "removed $THEME"
  elif [ -d "$THEME" ]; then warn "$THEME was not made by this installer, left in place"; fi
  ok "done: start EmulationStation"
  exit 0
fi

install_theme() {
say "Theme $THEME_NAME"
ORIG=""
for d in "$HOME/.emulationstation/themes/$THEME_SRC_NAME" "/etc/emulationstation/themes/$THEME_SRC_NAME"; do
  [ -f "$d/common.xml" ] && { ORIG="$d"; break; }
done
if [ -z "$ORIG" ]; then
  mkdir -p "$HOME/.emulationstation/themes"
  git clone -q --depth 1 "$THEME_REPO" "$HOME/.emulationstation/themes/$THEME_SRC_NAME" || die "could not download $THEME_REPO"
  ORIG="$HOME/.emulationstation/themes/$THEME_SRC_NAME"
fi
# the original gets the new systems and icons of its repository; a theme installed
# by RetroPie-Setup (esthemes) is in /etc and belongs to root
if [ -d "$ORIG/.git" ]; then
  if [ -w "$ORIG" ]; then up() { git -C "$ORIG" pull -q --ff-only; }
  else up() { sudo git -C "$ORIG" pull -q --ff-only; }; fi
  if up 2>/dev/null; then ok "original updated: $ORIG"
  else warn "could not update $ORIG (offline or changed by hand), using it as it is"; fi
else
  ok "original: $ORIG (not a git copy, used as it is)"
fi
# fresh copy: the copy follows the original (new systems, icons); the settings of
# its <videoplaylist> block are kept
KEEP="$(mktemp)"
[ -f "$THEME/common.xml" ] && python3 - "$THEME/common.xml" "$KEEP" <<'PY'
import re, sys
s = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"[ \t]*<!-- carousel-videos:begin -->.*?<!-- carousel-videos:end -->\n?", s, flags=re.S)
open(sys.argv[2], "w", encoding="utf-8").write(m.group(0) if m else "")
PY
if [ -d "$THEME" ] && [ ! -f "$MARK" ]; then
  warn "$THEME was not made by this installer: kept as $THEME.old"
  rm -rf "$THEME.old"; mv "$THEME" "$THEME.old"
fi
rm -rf "$THEME"
mkdir -p "$(dirname "$THEME")"
cp -a "$ORIG" "$THEME" && rm -rf "$THEME/.git" || die "could not copy the theme"
touch "$MARK"
ok "copy made again from the original: $THEME"

# Adds the playlist to common.xml; running it again replaces it (same result)
python3 - "$THEME/common.xml" "$KEEP" <<'PY' || die "could not edit $THEME/common.xml"
import re, sys
p = sys.argv[1]
kept = open(sys.argv[2], encoding="utf-8").read() if len(sys.argv) > 2 else ""
s = open(p, encoding="utf-8").read()
# remove an earlier version: this block, a previous live block, or the montage <video>
s = re.sub(r"\n?[ \t]*<!-- carousel-videos:begin -->.*?<!-- carousel-videos:end -->[ \t]*\n?", "\n", s, flags=re.S)
s = re.sub(r"\n?[ \t]*<!-- cygnus-bleu-flammes-video :.*?-->[ \t]*\n?", "\n", s, flags=re.S)
s = re.sub(r"\n?[ \t]*<feature supported=\"videoplaylist\">.*?</feature>[ \t]*\n?", "\n", s, flags=re.S)
s = re.sub(r"\n?[ \t]*<video name=\"cygnus-video\".*?</video>[ \t]*\n?", "\n", s, flags=re.S)
# the flames background goes behind the video
m = re.search(r"<image name=\"system-background\"[^>]*>(.*?)</image>", s, flags=re.S)
if not m:
    sys.exit("no system-background image in common.xml")
if "<zIndex>" not in m.group(1):
    body = m.group(1).rstrip() + "\n            <zIndex>1</zIndex>\n        "
    s = s[:m.start(1)] + body + s[m.end(1):]
block = '''    <!-- carousel-videos:begin -->
    <!-- Live game videos in the system carousel (Pi5_Handheld_system/carousel-videos).
         Inside a "feature" block: a standard EmulationStation skips it and shows the
         normal theme; only an EmulationStation with cygnus-video.patch plays the videos.
         Video layer in front of the flames (zIndex 1), behind the bar, mascot and
         console picture (zIndex 10) and the carousel logo (zIndex 40).
         Weight of a game = ratingBase + ratingBoost x rating^2 (rating 0 to 1).
         Name of the game at the top left, full, on up to nameLines balanced lines;
         off by default: turn on "GAME NAME ON CAROUSEL VIDEOS" in UI settings. -->
    <feature supported="videoplaylist">
        <view name="system">
            <videoplaylist name="cygnus-playlist" extra="true">
                <origin>0 0</origin>
                <pos>0 0</pos>
                <size>1 0.9375</size>
                <opacity>0.55</opacity>
                <clipDuration>6</clipDuration>
                <fadeDuration>2</fadeDuration>
                <ratingBase>0.15</ratingBase>
                <ratingBoost>2</ratingBoost>
                <unratedRating>0.5</unratedRating>
                <scanlines>0.12</scanlines>
                <showName>true</showName>
                <namePos>0.02 0.017</namePos>
                <nameWidth>0.45</nameWidth>
                <nameLines>3</nameLines>
                <nameFontPath>./_res/fonts/TitilliumWeb-Regular.ttf</nameFontPath>
                <nameFontSize>0.046</nameFontSize>
                <nameColor>FFFFFF</nameColor>
                <nameShadow>0.7</nameShadow>
                <zIndex>5</zIndex>
            </videoplaylist>
        </view>
    </feature>
    <!-- carousel-videos:end -->
'''
# settings changed by hand in the previous copy are kept (new settings get their default)
old_defaults = {"nameFontPath": "./_res/fonts/TitilliumWeb-SemiBold.ttf"}
for key, value in re.findall(r"<(\w+)>([^<]*)</\1>", kept):
    if old_defaults.get(key) == value.strip():
        continue
    block = re.sub(r"(<%s>)[^<]*(</%s>)" % (key, key), lambda m: m.group(1) + value + m.group(2), block, count=1)
i = s.rindex("</theme>")
s = s[:i].rstrip() + "\n\n" + block + s[i:]
open(p, "w", encoding="utf-8").write(s)
PY
python3 -c "import xml.dom.minidom,sys; xml.dom.minidom.parse(sys.argv[1])" "$THEME/common.xml" 2>/dev/null \
  || die "$THEME/common.xml is not valid XML anymore"
rm -f "$KEEP"
ok "playlist added to $THEME/common.xml"

# leftovers of the earlier montage version, if any
rm -rf "$THEME/_video"
[ -f /opt/retropie/configs/all/autostart.sh ] && sed -i '/cygnus_video_montage/d' /opt/retropie/configs/all/autostart.sh

cur="$(theme_get)"
if [ "$cur" != "$THEME_NAME" ]; then
  echo "${cur:-$THEME_SRC_NAME}" > "$STATE"
  theme_set "$THEME_NAME" && ok "theme in use: $THEME_NAME (was ${cur:-none})"
else
  ok "theme in use: $THEME_NAME"
fi
}

# -------------------------------------------------------------------- theme only
if [ "${1:-}" = theme ]; then
  [ -f "$MARK" ] || die "not installed yet: run bash install.sh first"
  es_closed || die "quit EmulationStation first (Start, Quit)"
  command -v git >/dev/null || die "git is missing: sudo apt install git"
  install_theme
  say "Done"
  echo "   Start EmulationStation."
  exit 0
fi

[ -z "${1:-}" ] || die "usage: bash install.sh [theme|remove|status]"

# ------------------------------------------------------------------- checks
[ -f "$PATCH" ] || die "cygnus-video.patch is missing next to install.sh"
[ -x "$RPS/retropie_packages.sh" ] || die "RetroPie-Setup not found in $RPS"
[ -x "$ESD/emulationstation" ] || die "EmulationStation is not installed in $ESD"
es_closed || die "quit EmulationStation first (Start, Quit)"
sudo true || die "sudo is needed"
command -v git >/dev/null || die "git is missing: sudo apt install git"

# ------------------------------------------------------------------- backup
say "Copy of the original EmulationStation"
if [ -d "$BACKUP" ]; then
  ok "already there: $BACKUP"
elif es_patched "$ESD"; then
  warn "the installed EmulationStation already has the patch and no copy exists:"
  warn "'remove' will reinstall the standard one with RetroPie-Setup"
else
  sudo cp -a "$ESD" "$BACKUP" || die "could not copy $ESD"
  ok "$BACKUP ($(du -sh "$BACKUP" | cut -f1))"
fi

# ----------------------------------------------------------------- packages
say "Packages to build EmulationStation"
# libcurl's development files must match the installed libcurl, which can come
# from trixie-backports (it then refuses the Trixie version)
if ! dpkg-query -W -f='${db:Status-Status}' libcurl4-openssl-dev 2>/dev/null | grep -qx installed; then
  sudo apt-get install -y -q libcurl4-openssl-dev >/dev/null 2>&1 \
    || sudo apt-get install -y -q -t trixie-backports libcurl4-openssl-dev >/dev/null 2>&1 \
    || die "could not install libcurl4-openssl-dev (apt-get install libcurl4-openssl-dev)"
fi
ok "libcurl4-openssl-dev $(dpkg-query -W -f='${Version}' libcurl4-openssl-dev)"
sudo "$RPS/retropie_packages.sh" emulationstation depends >/dev/null 2>&1 || warn "RetroPie-Setup 'depends' reported a problem, continuing"
sudo apt-get install -y -q libvlc-dev libfreetype-dev libfreeimage-dev libsdl2-dev rapidjson-dev libasound2-dev cmake >/dev/null 2>&1 \
  || die "could not install the build packages (libvlc-dev libfreetype-dev libfreeimage-dev libsdl2-dev rapidjson-dev libasound2-dev cmake)"
ok "build packages"

# -------------------------------------------------------------------- build
say "EmulationStation with the videoplaylist patch (about 15 minutes)"
sudo rm -rf "$BUILD"                      # fresh sources, no earlier patch left
sudo "$RPS/retropie_packages.sh" emulationstation sources >/dev/null 2>&1 || die "RetroPie-Setup could not download the sources"
[ -d "$BUILD/.git" ] || die "no sources in $BUILD"
sudo git -C "$BUILD" apply --check "$PATCH" 2>/dev/null \
  || die "the patch does not fit this EmulationStation version ($(git -C "$BUILD" log -1 --format=%h 2>/dev/null)), nothing was changed"
sudo git -C "$BUILD" apply "$PATCH" || die "git apply failed, nothing was changed"
ok "patch applied"
# keeps the interface language (../language) when it is installed
LANG_PATCH="$SRC/../language/es-language.patch"
if [ -f "$ESCFG/.language-patch" ]; then
  [ -f "$LANG_PATCH" ] || die "the language patch is installed but $LANG_PATCH is missing: clone the whole repository"
  sudo git -C "$BUILD" apply --check "$LANG_PATCH" 2>/dev/null || die "es-language.patch does not fit this EmulationStation version, nothing was changed"
  sudo git -C "$BUILD" apply "$LANG_PATCH" || die "git apply es-language.patch failed, nothing was changed"
  ok "language patch kept (../language)"
  # newer texts of the patch (menu entry of the game name)
  for f in "$SRC"/../language/*.ini; do
    [ -f "$ESCFG/lang/$(basename "$f")" ] && install -m 644 "$f" "$ESCFG/lang/"
  done
fi
sudo "$RPS/retropie_packages.sh" emulationstation build > /tmp/carousel-videos-build.log 2>&1
es_patched "$BUILD" || die "the build failed, nothing was changed. Log: /tmp/carousel-videos-build.log"
ok "built"

# ------------------------------------------------------------------ install
es_closed || die "EmulationStation was started during the build: quit it and run this again"
sudo "$RPS/retropie_packages.sh" emulationstation install >/dev/null 2>&1
if ! es_patched "$ESD"; then
  # RetroPie-Setup empties the folder before copying: never leave it broken
  if [ -d "$BACKUP" ] && [ -x "$BACKUP/emulationstation" ]; then
    sudo rm -rf "$ESD"; sudo cp -a "$BACKUP" "$ESD"
    die "install failed: the original EmulationStation was put back"
  fi
  die "install failed: run 'sudo $RPS/retropie_packages.sh emulationstation' to reinstall it"
fi
ok "installed in $ESD"
sudo "$RPS/retropie_packages.sh" emulationstation clean >/dev/null 2>&1 && ok "build folder removed"

install_theme

say "Done"
echo "   Start EmulationStation. Settings: the <videoplaylist> block at the end of"
echo "   $THEME/common.xml"
echo "   To go back: bash $SRC/install.sh remove"
