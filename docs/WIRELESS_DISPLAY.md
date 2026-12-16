# Wireless display

Plays the console on a TV over Wi-Fi. Sunshine runs on the Pi, Moonlight on the TV (here a Sony Bravia with Google TV).

In EmulationStation: **RetroPie** menu, **ecran-sans-fil**.

| Mode | Picture | Sound | Cost on the Pi |
|---|---|---|---|
| 1 | Console only | Console, plain ALSA | none, nothing runs |
| 2 | Console and TV | TV, through PipeWire | about one CPU core |
| 3 | TV only, console screen dark | TV | about one CPU core |

## First use after a rebuild

1. Run `./install.sh 60`, after step 50.
2. Give Sunshine a user name and password: `sunshine --creds <name> <password>`.
3. Reserve the Pi's IP address in the router.
4. Choose mode 2 in the menu.
5. On the TV, install Moonlight, pick the Pi and read the 4-digit PIN.
6. On a computer, open `https://<pi address>:47990`, log in, and type the PIN. The browser warns about the certificate, which is normal.
7. Moonlight settings: 720p, 60 fps, 10 Mb/s, H.264, "Play audio on PC" off. Launch **Desktop**.

## Good to know

- Emulators that start their own X session (3DS and others) break the capture. Sunshine restarts by itself about 4 seconds later. Reconnect once in Moonlight. Its message about the firewall can be ignored.
- The Pi 5 has no H.264 encoder, so the processor does it. At 800 × 480 even 3DS games stay playable.
- If the stream drops after a while, check that Wi-Fi power saving is off: `iw dev wlan0 get power_save`.
- In mode 3 the console screen sometimes flashes white for an instant.
- After a Sunshine update, run `./install.sh 60` again if the picture is black.

## Files

| File | Role |
|---|---|
| `~/RetroPie/retropiemenu/ecran-sans-fil.sh` | the menu |
| `~/.config/sunshine/sunshine.conf` | capture and encoder settings |
| `~/.config/sunshine/bascule-es.sh` | restarts EmulationStation when the screen changes |
| `~/.config/sunshine/relance-sunshine.sh` | restarts Sunshine for X emulators, called by `runcommand-onstart.sh` |
| `~/.config/sunshine/volume-100.sh` | sets the USB audio adapter to 100 % |
| `~/.asoundrc.alsa-direct`, `~/.asoundrc.pipewire` | the two sound setups |
| `/opt/retropie/configs/all/autostart.sh` | goes back to plain ALSA at every boot |

These come back with step 50, once `backup.py` has saved them.
