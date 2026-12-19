# Background music for EmulationStation

<img src="imp.png" width="120" align="right" alt="MP3 icon">

Music in the system carousel and in the RetroPie menu, nowhere else:

- entering a game list fades the music out and pauses it;
- coming back to the carousel fades it back in, **where it stopped**;
- during a game it stays paused; entries of the RetroPie menu (Wireless display, RetroPie-Setup…) stop it so they get the sound card;
- one folder of MP3 files (Side-A), shuffled again at each round, in a loop, never the same track twice in a row;
- the fades only touch the music: menu sounds and game videos keep their volume.

It works on its own, so it can be added to another RetroPie console on Trixie. From SSH, without `sudo`, EmulationStation closed:

```bash
git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
bash Pi5_Handheld_system/background-music/install.sh             # menu in French
BGM_LANG=en bash Pi5_Handheld_system/background-music/install.sh # menu in English
```

Then copy MP3 files into `/home/pi/RetroPie/retropiemenu/imp/music/bgm/A-SIDE/` and start EmulationStation. To take it out: `bash install.sh remove` (the MP3 files stay).

## Joypad

| Button | Action |
|---|---|
| L2 | previous track |
| R2 | next track |
| L3 | music on / off (kept after a restart) |
| R3 | pause / resume (stays paused through game lists until R3 again) |

The buttons act only in the carousel and the RetroPie menu, never in a game list or a game. Their numbers come from, in this order: `/opt/retropie/configs/imp/bgm/boutons.cfg`, `es_input.cfg`, then the RetroArch file of the joypad. The handheld's Teensy LC gets `boutons-teensy.cfg`. To see the numbers of another joypad:

```bash
python3 /opt/retropie/configs/imp/bgm/bgm-boutons.py --test
printf 'precedente=11\nsuivante=13\nonoff=14\npauseman=15\n' > /opt/retropie/configs/imp/bgm/boutons.cfg
```

## Menu

RetroPie menu, **Background Music**: music on/off, pause/resume, previous track, next track, **{Volume}** (10 to 100 %, right away) and **{Fade}** (none, 1, 2 or 4 seconds).

## How it works

| Part | Where | Role |
|---|---|---|
| `bgm-player.sh` | `/opt/retropie/configs/imp/bgm` | mpg123 in remote mode (`-R`): its own `PAUSE` keeps the exact position |
| `bgm-ctl.sh` | same | play, pause, tracks, fades, on/off, volume |
| `bgm-boutons.py` | same | reads the joypad, started by `autostart.sh` |
| `bgm-asound.sh` | same | ALSA: shared output (`dmix`) and a `bgm` device with its own volume (`BGM`) |
| event scripts | `/opt/retropie/configs/all/emulationstation/scripts/*/bgm.sh` | `system-select` = carousel, `game-select` = game list (or the RetroPie menu), `game-start`, `game-end`, `quit` |
| [`retropiemenu.sh`](../system/retropiemenu.sh) | `/opt/retropie/configs/all` | launcher of the RetroPie menu entries, shared with Wireless display |

EmulationStation sends `system-select` and `game-select` when a button is **released**: A opens a game list, then its release sends `game-select`; B goes back, then its release sends `system-select`.

Sound goes through `dmix`, so the music, the menu sounds and the videos can play together. With [Wireless display](../wireless-display/README.md) streaming, the same `bgm` device goes through PipeWire, so the music is heard in Moonlight too.

### The menu launcher

The stock RetroPie menu runs its entries with `sudo retropie_packages.sh retropiemenu launch`. On Debian Trixie, `sudo` puts the command in a pseudo-terminal (`Defaults use_pty`). When arrow keys arrive quickly from the joypad, `dialog` can then receive the Esc of an arrow key alone and close. [`system/retropiemenu.sh`](../system/retropiemenu.sh), installed by both this folder and Wireless display, runs the menus listed in its `DIRECT` line (Wireless display) like runcommand does: joy2key and `bash`, as the user, with no `sudo` in between. Background Music entries run directly. Everything else goes the stock way.

## IMP

The folders, the menu layout and the icons come from [IMP](https://github.com/RapidEdwin08/imp) by RapidEdwin08 (GPL-3.0); the installer downloads the icons from it. IMP itself is not needed. When IMP is installed, the installer turns its player off (start at boot, runcommand hooks, `.bashrc`) and moves its old menu entries to `retropiemenu/imp/.imp-original`.
