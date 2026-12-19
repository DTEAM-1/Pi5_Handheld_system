# Wireless display for RetroPie

<img src="wireless-display.png" width="140" align="right" alt="TV icon">

Shows the console on a TV over Wi-Fi, picture and sound. [Sunshine](https://github.com/LizardByte/Sunshine) runs on the Raspberry Pi and [Moonlight](https://moonlight-stream.org) on the TV. It adds **Wireless display** to the RetroPie menu.

- Any TV, box, phone, tablet or computer that runs Moonlight will do.
- Nothing runs while it is off, so games keep their full speed.
- The console always starts on its own screen.

## Install

Needs RetroPie on 64-bit Raspberry Pi OS or Debian **Trixie**. Made and used on a Raspberry Pi 5. From SSH, as the RetroPie user, without `sudo`:

```bash
git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
bash Pi5_Handheld_system/wireless-display/install.sh
```

It installs only what is missing, and upgrades or removes nothing. Restart the console at the end.

**Passwords:** the scripts never ask for one, read one or store one. If `[sudo] password` appears, it is the system asking, and only the system sees the answer. The login of the Sunshine web page is created by you, on that page.

Run it again at any time to update. To take it out: `bash install.sh remove`.

## Get Moonlight on the TV

| TV or device | How |
|---|---|
| Google TV, Android TV (Sony, TCL, Hisense, Philips, Chromecast, Shield...) | Play Store: *Moonlight Game Streaming* |
| Fire TV | Amazon Appstore: *Moonlight Game Streaming* |
| Apple TV, iPhone, iPad | App Store: *Moonlight Game Streaming* |
| Android phone or tablet | Play Store |
| LG (webOS) | Not in LG's store. Turn on Developer Mode, then install [moonlight-tv](https://github.com/mariotaku/moonlight-tv) with webOS Dev Manager from a computer |
| Samsung (Tizen 5.5 or newer, 2020 and later) | Not in Samsung's store. Turn on Developer Mode, then install [moonlight-chrome-tizen](https://github.com/OneLiberty/moonlight-chrome-tizen) from a computer |
| Roku, older or other TVs | Plug in a Google TV or Fire TV stick, an Apple TV, or a computer |
| Windows, macOS, Linux | [moonlight-stream.org](https://moonlight-stream.org) |

Only Google TV was tested with this console. LG and Samsung use unofficial apps, so a TV update can break them.

## Connect a TV, once

1. Put the TV and the console on the same network. 5 GHz Wi-Fi or a cable for the TV is best.
2. On the console: RetroPie menu, **Wireless display**, **Console screen + TV**.
3. On the TV, open Moonlight and pick the console. Not listed? Choose *Add PC* and type the address shown in the Wireless display menu.
4. The TV shows a 4-digit PIN.
5. On a phone or computer, open `https://<console address>:47990`. The browser warns about the certificate: continue, it is your own console. The first time, the page asks you to create its login: do it right after installing. Then open the **PIN** page and type the PIN.

Moonlight settings to start with:

| Setting | Value |
|---|---|
| Resolution | 720p, or 1080p if the console screen is larger |
| Frame rate | 60 |
| Bitrate | 10 Mb/s |
| Codec | H.264 |
| Play audio on the PC | off |

Turn on the TV's game mode.

## Use it

1. RetroPie menu, **Wireless display**, choose a mode.
2. On the TV: Moonlight, the console, **Desktop**.
3. Play with the console's own controls.

| Mode | Picture | Sound |
|---|---|---|
| Console screen only | console | console |
| Console screen + TV | both | TV |
| TV only | TV, the console screen is dark | TV |

**TV only** needs a Raspberry Pi with one HDMI screen and one free HDMI port. Otherwise it is not in the menu. To leave it, open the same menu on the TV and choose the first option, or restart the console.

## Good to know

- **Emulators that start their own X session** (3DS, Dreamcast, PSP, GameCube and others on RetroPie) stop the picture. Sunshine restarts about 4 seconds later. Connect again in Moonlight. Its message about the firewall can be ignored. Leaving the game needs no reconnection.
- The Pi 5 has no H.264 encoder: the processor does it, about one core at 800 × 480.

| Problem | Try |
|---|---|
| The console is not listed on the TV | Same network? Guest Wi-Fi often isolates devices. Add it by address |
| Black picture after a system update | Choose the mode again, it restores the capture right |
| Sound stays on the console | Turn off *Play audio on the PC* in Moonlight |
| Stutter or cuts | 5 GHz, closer to the router, 5 Mb/s, and check `iw dev wlan0 get power_save` says off |
| The address changes | Reserve it in the router |
| Login forgotten | `sunshine --creds <name> <password>` |
| The menu closes or flashes when scrolling fast with the joypad | Run `install.sh` from the whole repository: it adds the menu launcher (`system/retropiemenu.sh`), which opens Wireless display without `sudo`. Through `sudo` (Debian Trixie, `use_pty`) quick arrow keys can arrive cut in two |
| Anything else | *Show the log* in the menu |

## What it changes on the console

| File | Change |
|---|---|
| `/opt/retropie/supplementary/wireless-display/` | the program |
| `/opt/retropie/configs/all/wireless-display.conf` | its settings |
| `~/RetroPie/retropiemenu/`, its `gamelist.xml` | the menu entry and icon |
| `/opt/retropie/configs/all/retropiemenu.sh`, `es_systems.cfg` | launcher of the RetroPie menu entries, so Wireless display opens without `sudo` (an IMP launcher is only patched) |
| `autostart.sh`, `runcommand-onstart.sh` | a few marked lines |
| `~/.asoundrc` | PipeWire while streaming, your own file the rest of the time |
| `/usr/local/sbin/wireless-display-root`, `/etc/sudoers.d/wireless-display` | the few actions that need root |
| `/boot/firmware/cmdline.txt` | resolution of the free HDMI port, only if you accept *TV only* |
| NetworkManager | Wi-Fi power saving off |

Earlier versions of the changed files go to `~/wireless-display-old-<date>/`. If PipeWire or PulseAudio was already in use, the sound setup is left alone.

It only listens on your local network. Do not open its ports on the router.
