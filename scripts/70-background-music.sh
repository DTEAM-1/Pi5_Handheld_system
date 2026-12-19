#!/bin/bash
# Background music in EmulationStation: carousel and RetroPie menu, joypad L2/R2/L3/R3
. "$(dirname "$0")/lib.sh"
N=$(dac_card) || die "USB audio adapter $DAC_USBID not found (lsusb)"
BGM_CARD="$N" exec bash "$REPO/background-music/install.sh"
