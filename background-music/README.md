# Background music for EmulationStation

<img src="imp.png" width="120" align="right" alt="MP3 icon">

> **A light, fixed version of [IMP – Integrated Media Player](https://github.com/RapidEdwin08/imp), by [RapidEdwin08](https://github.com/RapidEdwin08).**
> IMP did the groundwork: the music folders, the RetroPie menu and its icons. This version keeps only the background music, with a new player and fixes for Debian Trixie (see [Credits: IMP](#credits-imp)). For everything else IMP does (playlists, Side-B, Internet radio…), use IMP itself. Thanks to RapidEdwin08.

Music in the system carousel and in the RetroPie menu, nowhere else:

- entering a game list fades the music out and pauses it;
- coming back to the carousel fades it back in, **where it stopped**;
- during a game it stays paused; entries of the RetroPie menu (Wireless display, RetroPie-Setup…) stop it so they get the sound card;
- one folder of MP3 files (Side-A), shuffled again at each round, in a loop, never the same track twice in a row;
- the fades only touch the music: menu sounds and game videos keep their volume.

It works on its own, so it can be added to another RetroPie system on Debian Trixie: Raspberry Pi 5, Raspberry Pi 4 (64-bit) or an x86-64 PC. From SSH or a terminal, as the RetroPie user, without `sudo`, EmulationStation closed:

```bash
git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
bash Pi5_Handheld_system/background-music/install.sh             # menu in the language of EmulationStation
BGM_LANG=fr bash Pi5_Handheld_system/background-music/install.sh # menu always in French
```

The menu follows the language chosen in EmulationStation (**UI settings > Language**, see [language](../language/README.md)); without it, the menu is in English. `BGM_LANG=fr` or `en` forces one, for an EmulationStation without the language choice.

Then copy MP3 files into `~/RetroPie/retropiemenu/imp/music/bgm/A-SIDE/` and start EmulationStation. To take it out: `bash install.sh remove` (the MP3 files stay).

## Sound card

The installer picks the card by itself: the one already in `~/.asoundrc`, else a USB adapter, else the first card that is not a Pi HDMI output. To choose: `BGM_CARD=<number>` (see `aplay -l`), and `BGM_DEVICE=<number>` for a card with several outputs (HDMI on a PC is often device 3).

| System | What the installer does |
|---|---|
| Plain ALSA (RetroPie on Raspberry Pi OS Lite, Pi 5 or Pi 4 with USB or jack output, PC without a sound server) | shared output (`dmix`) in `~/.asoundrc`, so music, menu sounds and videos play together |
| PipeWire or PulseAudio already running (desktop PC) | only adds the `bgm` device on top of the sound server; force it with `BGM_AUDIO=system` |
| HDMI of a Pi 4 / Pi 5 with plain ALSA | `bgm` device without `dmix` (that output takes IEC958 frames, which `dmix` cannot mix): menu sounds may stay silent while music plays. A USB or jack output, or PipeWire, avoids it |

On a PC the `joydev` module is loaded (also at boot) if no `/dev/input/js*` exists, so the joypad buttons work.

## Installing over an existing setup

Running the installer again, or over a console already fixed by hand, changes only what is missing:

- volume, fade length, `boutons.cfg` and the MP3 files are kept;
- `~/.asoundrc*` files that already have a shared output and the `bgm` device are not touched; others are saved once as `*.before-background-music`;
- an older player still running is stopped before the files are replaced;
- IMP: what is already off stays off, nothing is moved twice; its launcher (even patched by hand) is saved as `retropiemenu.sh.before-handheld`;
- `es_systems.cfg` is saved once (`.before-retropiemenu`), and only if it changes;
- the line in `autostart.sh` is never added twice.

`install.sh remove` puts back the RetroPie entry of `es_systems.cfg` and the previous launcher (IMP's if it was there). It does not turn IMP's own player back on: reinstall IMP for that.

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

What keeps the music in the right place:

- **Moving between game lists** (left/right in a list) sends no event in a standard EmulationStation, and a release during the slide can be lost: the music could stay off back in the RetroPie menu, or keep playing in a game list. The EmulationStation of [Carousel videos](../carousel-videos/README.md) also sends the event each time a view is shown. With a standard EmulationStation, the next button pressed puts the music right.
- **One player only**: views shown at the same moment (start of EmulationStation) could start two players, and the second one could not be paused. A lock keeps one.
- **EmulationStation closed another way** than its menu (window closed, F4, Ctrl+C in a terminal, crash) sends no `quit`: the player sees within about 4 seconds that EmulationStation is gone and stops.
- **Player stopped by hand** (`pkill mpg123`): the next view starts the music again, no reboot needed.

Sound goes through `dmix` (or the sound server), so the music, the menu sounds and the videos can play together. With [Wireless display](../wireless-display/README.md) streaming, the same `bgm` device goes through PipeWire, so the music is heard in Moonlight too.

### The menu launcher

The stock RetroPie menu runs its entries with `sudo retropie_packages.sh retropiemenu launch`. On Debian Trixie, `sudo` puts the command in a pseudo-terminal (`Defaults use_pty`). When arrow keys arrive quickly from the joypad, `dialog` can then receive the Esc of an arrow key alone and close. [`system/retropiemenu.sh`](../system/retropiemenu.sh), installed by both this folder and Wireless display, runs the menus listed in its `DIRECT` line (Wireless display) like runcommand does: joy2key and `bash`, as the user, with no `sudo` in between. Background Music entries run directly. Everything else goes the stock way.

## Credits: IMP

[IMP – Integrated Media Player](https://github.com/RapidEdwin08/imp) is by **RapidEdwin08** (GPL-3.0). This folder is a light, fixed version of it:

| From IMP | Changed here |
|---|---|
| folders `retropiemenu/imp/music/bgm/A-SIDE`, settings in `/opt/retropie/configs/imp` | only Side-A, shuffled in a loop |
| RetroPie menu layout and its icons (downloaded from IMP by the installer, not copied here) | menu cut to on/off, pause, tracks, volume, fade |
| music in EmulationStation | plays only in the carousel and the RetroPie menu, fades out and pauses in game lists, resumes where it stopped |
| | fixes for Debian Trixie: the sound card shared with EmulationStation (`dmix`) instead of held by the player, `es_systems.cfg` edited whatever its exact layout, RetroPie menus that closed when arrows came fast (`sudo` with `use_pty`) |
| | joypad buttons L2, R2, L3, R3; music heard in Moonlight with Wireless display |

IMP itself is not needed. When it is installed, the installer turns its player off (start at boot, runcommand hooks, `.bashrc`) and moves its old menu entries to `retropiemenu/imp/.imp-original`.
