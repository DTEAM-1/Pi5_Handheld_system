#!/bin/bash
# RetroPie, its basic packages and my extra modules
. "$(dirname "$0")/lib.sh"
if [ -d "$RPS/.git" ]; then ok "RetroPie-Setup is already there"
else say "Downloading RetroPie-Setup"; git clone --depth 1 https://github.com/RetroPie/RetroPie-Setup.git "$RPS" || die "git clone failed"; fi

say "Extra modules"
EXT="$RPS/ext/Pi5-Handheld/scriptmodules"; mkdir -p "$EXT"
cp -R "$REPO/scriptmodules/." "$EXT/"
[ -d "$SET/scriptmodules" ] && cp -R "$SET/scriptmodules/." "$EXT/"      # versions saved from the console
L="$SET/manifest/retropie-extra-modules.txt"
if [ -f "$L" ] && grep -qv '^#' "$L"; then
  rm -rf /tmp/rpextra
  if git clone -q --depth 1 https://github.com/Exarkuniv/RetroPie-Extra.git /tmp/rpextra; then
    while IFS= read -r m; do
      case "$m" in ''|'#'*) continue;; esac
      mkdir -p "$EXT/${m%/*}"; S="/tmp/rpextra/scriptmodules/$m"
      [ -f "$S.sh" ] && cp "$S.sh" "$EXT/$m.sh" || warn "$m is no longer in RetroPie-Extra"
      [ -d "$S" ] && cp -R "$S" "$EXT/${m%/*}/"
    done < "$L"
    rm -rf /tmp/rpextra
  else warn "RetroPie-Extra download failed, its modules will be missing"; fi
fi
mkdir -p "$EXT/emulators"
curl -fsSL https://raw.githubusercontent.com/DTEAM-1/Borked3DS-rpi/master/borked3ds.sh -o /tmp/borked3ds.sh \
  && bash -n /tmp/borked3ds.sh && mv /tmp/borked3ds.sh "$EXT/emulators/borked3ds.sh" && ok "newest borked3ds.sh"
for f in "$EXT"/*/*.sh; do
  bash -n "$f" 2>/dev/null && ok "$(basename "$f" .sh)" || { warn "$(basename "$f") has a syntax error, left out"; rm -f "$f"; }
done

say "RetroPie basic install (hours: most packages are built on the Pi)"
sudo "$RPS/retropie_packages.sh" setup basic_install || warn "some packages failed, see $RPS/logs"
[ -x /opt/retropie/supplementary/runcommand/runcommand.sh ] || die "RetroPie is not installed, see $RPS/logs"
command -v emulationstation >/dev/null || die "EmulationStation is not installed, see $RPS/logs"
sudo "$RPS/retropie_packages.sh" autostart enable && ok "EmulationStation starts at boot"

say "Theme"
T="/etc/emulationstation/themes/$(basename "$THEME_REPO")"
if [ -d "$T" ]; then ok "already there"; else sudo git clone --depth 1 "$THEME_REPO" "$T" && ok "$T" || warn "theme download failed"; fi
say "Step 30 done"
