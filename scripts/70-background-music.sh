#!/bin/bash
# Background music in EmulationStation: carousel and RetroPie menu, joypad L2/R2/L3/R3
. "$(dirname "$0")/lib.sh"
# The USB audio adapter of the handheld when it is there; otherwise the installer finds the card
if N=$(dac_card); then export BGM_CARD="$N"; else echo "   USB audio adapter $DAC_USBID not found: the installer picks the sound card"; fi
exec bash "$REPO/background-music/install.sh"
