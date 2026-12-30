# Pi 5 handheld RetroPie console

A home-made handheld built around a Raspberry Pi 5, in a case made of coffee sticks, popsicle sticks and recycled parts. This repository holds everything needed to rebuild it from an empty microSD card: wiring, Teensy firmware, settings, wireless display and install scripts.

**No games, no BIOS files, no game pictures, no passwords, no personal data.**

![System overview](docs/images/1-system-overview.png)

| | |
|---|---|
| Board | Raspberry Pi 5, 8 GB |
| System | Raspberry Pi OS Lite 64-bit, Trixie (Debian 13) |
| Graphics | Mesa from `trixie-backports`, Vulkan (V3DV) |
| Front end | RetroPie, EmulationStation, [cygnus-blue-flames](https://github.com/DTEAM-1/cygnus-blue-flames) theme, with live game videos in the system carousel |
| Screen | Waveshare 800 × 480, HDMI, USB touch |
| Controls | 16 buttons and 2 analog sticks on a Teensy LC |
| Sound | USB adapter, volume wheel, headphone jack, TPA2016 amplifier, 2 speakers |
| Power | USB-C power bank, 10 000 mAh |
| Size | 225 × 110 × 45 mm (8.86 × 4.33 × 1.77 in) |

## Rebuild from scratch

Allow a full day. Most of it is the Pi building emulators on its own.

### 1. Prepare the card

In Raspberry Pi Imager, choose **Raspberry Pi 5**, then **Raspberry Pi OS Lite (64-bit)**, Trixie. In the settings:

- user name: **`pi`** (required, the saved settings use `/home/pi`)
- your Wi-Fi, 5 GHz if possible
- SSH turned on

### 2. Flash the Teensy LC

See [docs/HARDWARE.md](docs/HARDWARE.md#teensy-lc). If the Teensy from the console is still good, it already has its firmware.

### 3. Run the steps

Use the official 27 W power supply, not the power bank. Connect with SSH:

```bash
sudo apt update && sudo apt install -y git tmux
git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
cd Pi5_Handheld_system
tmux new -A -s rebuild      # keeps running if SSH drops
./install.sh next
```

Run `./install.sh next` again after each step. `./install.sh` alone shows where you are.

| Step | What it does | Time |
|---|---|---|
| 10 | Updates, `trixie-backports`, Mesa, screen, I2C and PWM settings. **Reboot after this one** | minutes |
| 20 | Fan, amplifier and sound | minutes |
| 30 | RetroPie, my extra modules, theme | hours |
| 40 | Every emulator the console had | hours |
| 50 | My settings | minutes |
| 60 | Wireless display | minutes |
| 70 | Background music in EmulationStation | minutes |
| 75 | Bluetooth headphones | minutes |
| 80 | Game videos in the system carousel (rebuilds EmulationStation) | about 15 minutes |
| 85 | EmulationStation in French (rebuilds EmulationStation, keeps the videos) | about 15 minutes |
| 90 | Checks everything, changes nothing | seconds |

Every step can be run again: `./install.sh 40` retries only what is missing. Quit EmulationStation before steps 50, 70, 80 and 85.

### 4. Finish by hand

1. Type in the passwords and keys listed at the end of step 50.
2. Copy games, BIOS files and saves back to `/home/pi/RetroPie`.
3. Pair the TV: [Wireless display](#wireless-display).
4. If you want my 3.0 GHz overclock, set `OVERCLOCK=yes` in `config.env`, run `./install.sh 10` and reboot.

## Wireless display

<img src="wireless-display/wireless-display.png" width="120" align="right" alt="TV icon">

Play on a TV over Wi-Fi, picture and sound, with no cable and no extra hardware on the console. Sunshine runs on the Pi and Moonlight on the TV. Nothing runs while it is off.

It works on its own, so it can be added to another RetroPie console on 64-bit Trixie. From SSH, without `sudo`:

```bash
git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
bash Pi5_Handheld_system/wireless-display/install.sh
```

Restart the console, then open the RetroPie menu and choose **Wireless display**:

| Menu line | Picture | Sound |
|---|---|---|
| Console screen only (streaming off) | console | console |
| Console screen + TV | both | TV |
| TV only (console screen off) | TV | TV |

The menu also shows the console's address, the steps to connect a TV, and a log for troubleshooting.

**Connect a TV, once:**

1. Install Moonlight on the TV: from the app store on Google TV, Android TV, Fire TV and Apple TV. LG and Samsung need an unofficial app. For other TVs, plug in a streaming stick.
2. On the console, choose **Console screen + TV**.
3. On the TV, open Moonlight and pick the console. It shows a 4-digit PIN.
4. On a phone or computer, open `https://<console address>:47990`, log in and type the PIN.
5. In Moonlight, start **Desktop**.

Some emulators (3DS, Dreamcast, PSP, GameCube and others) start their own X session. The picture stops when they open: reconnect once in Moonlight.

The wireless display scripts never ask for, read or store a password. To take it out, from the repository folder: `bash wireless-display/install.sh remove`.

Full guide, with each type of TV, Moonlight settings and troubleshooting: [wireless-display/README.md](wireless-display/README.md).

## Background music

<img src="background-music/imp.png" width="120" align="right" alt="MP3 icon">

A light, fixed version of [IMP – Integrated Media Player](https://github.com/RapidEdwin08/imp) by RapidEdwin08: same folders, menu and icons, background music only, fixed for Debian Trixie.

Music in the system carousel and the RetroPie menu only. Opening a game list fades it out and pauses it; coming back fades it in where it stopped. One folder of MP3 files, shuffled, in a loop. On the joypad: **L2** previous track, **R2** next track, **L3** music on/off, **R3** pause/resume. The RetroPie menu has a **Background Music** entry for the same, plus volume and fade length. With Wireless display, the music plays in Moonlight too.

Step 70 installs it. It also works on its own, on another RetroPie system on Debian Trixie, Pi 5, Pi 4 (64-bit) or x86-64 (EmulationStation closed):

```bash
bash Pi5_Handheld_system/background-music/install.sh     # menu in the language of EmulationStation
```

Then copy MP3 files into `/home/pi/RetroPie/retropiemenu/imp/music/bgm/A-SIDE/`. Details: [background-music/README.md](background-music/README.md).

## Bluetooth headphones

<img src="bluetooth-headphones/bluetooth-headphones.png" width="120" align="right" alt="Headphones icon">

The RetroPie menu entry **Bluetooth headphones** sends all the sound of the console, games, videos and background music, to Bluetooth headphones. It searches, shows the headphones it finds, connects, sets the volume and unpairs. A Bluetooth joypad can stay connected. The console always goes back to its own speakers when EmulationStation is quit and at every start, and nothing runs while the headphones are off.

Step 75 installs it. It also works on its own, on another RetroPie console on Trixie:

```bash
bash Pi5_Handheld_system/bluetooth-headphones/install.sh            # remove: takes it out again
```

Bluetooth adds a delay to the sound: see [bluetooth-headphones/README.md](bluetooth-headphones/README.md).

## Game videos in the system carousel

In the system carousel, the videos of the system's own games play one after another, full screen and semi-transparent over the blue flames, behind the mascot, the console picture and the logo. Silent, 6 seconds each with a 2-second crossfade, and the **best rated games come back more often**. The Favorites, Last Played and All Games collections play their own games. Nothing is prepared in advance: the videos are read live from the game lists.

The stock EmulationStation cannot do this, so step 80 rebuilds it with a patch and makes a copy of the theme, **cygnus-bleu-flammes-video**. The original EmulationStation is kept, and one command puts it back. It also works on its own, on another RetroPie console on Trixie (EmulationStation closed):

```bash
bash Pi5_Handheld_system/carousel-videos/install.sh            # about 15 minutes on a Pi 5
bash Pi5_Handheld_system/carousel-videos/install.sh theme      # theme only: new systems and icons of cygnus-blue-flames
bash Pi5_Handheld_system/carousel-videos/install.sh remove     # back to the original EmulationStation and theme
```

After a RetroPie update of EmulationStation, the theme still works without the videos: run step 80 again. Settings (opacity, timing, how much the ratings count) and how it works: [carousel-videos/README.md](carousel-videos/README.md).

## EmulationStation in French

The stock EmulationStation only speaks English. Step 85 adds a **LANGUAGE** choice at the top of **Main menu > UI settings** and a complete French translation: menus, messages, help bar, game list labels and the RetroPie menu entries, Wireless display, Bluetooth headphones and Background Music included. Their blue menus follow the same choice. Game names are never translated, and in English the screens stay identical to the stock EmulationStation.

The language file format comes from [ES-X by Renetrox](https://github.com/Renetrox/EmulationStation-X), whose other languages can be dropped in the same folder. It also works on its own, on another RetroPie console on Trixie (EmulationStation closed):

```bash
bash Pi5_Handheld_system/language/install.sh            # about 15 minutes on a Pi 5, then French
bash Pi5_Handheld_system/language/install.sh remove     # back to the English-only EmulationStation
```

It keeps the carousel videos, and step 80 keeps the language. After a RetroPie update of EmulationStation, everything is in English again: run step 85 again. Details, and how to edit or add a translation: [language/README.md](language/README.md).

## Keep this repository up to date

`settings/` is filled by a script that runs **on the console**. Until it has run once, steps 40 and 50 have nothing of mine to restore. Run it again after any change worth keeping:

```bash
cd ~/Pi5_Handheld_system && git pull && python3 backup.py
```

It keeps only what RetroPie and GitHub cannot give back, and removes passwords and personal data. Details and publishing: [docs/BACKUP.md](docs/BACKUP.md).

## Folders

| Folder | Content |
|---|---|
| [`docs/`](docs) | Hardware, backup, the 8 diagrams, photos |
| [`firmware/`](firmware) | Teensy LC sketch |
| [`system/`](system) | Fan and amplifier services, Wi-Fi setting, RetroPie menu launcher (Wireless display without `sudo`) |
| [`wireless-display/`](wireless-display) | Wireless display for any RetroPie on Trixie: installer, menu, guide for each type of TV |
| [`bluetooth-headphones/`](bluetooth-headphones) | Bluetooth headphones from the RetroPie menu: installer, menu |
| [`background-music/`](background-music) | Background music in EmulationStation: installer, player, joypad buttons, menu |
| [`carousel-videos/`](carousel-videos) | Game videos in the system carousel: EmulationStation patch, installer with a way back |
| [`language/`](language) | EmulationStation in French: language patch, `fr.ini`, installer with a way back |
| [`scriptmodules/`](scriptmodules) | RetroPie modules that RetroPie-Setup does not include |
| [`tools/`](tools) | `mamehotkeys.sh`: RetroArch-style hotkeys for standalone MAME |
| [`settings/`](settings) | My settings, written by `backup.py` |
| [`scripts/`](scripts) | The install steps |
| `config.env` | Versions and choices, read by every step |

## Not in this repository

Keep a separate copy of these, for example an image of the microSD card or a USB drive:

| What | Where on the console |
|---|---|
| Games and BIOS files | `/home/pi/RetroPie/roms`, `/home/pi/RetroPie/BIOS` |
| Saves and save states | next to the games, and in each emulator's own folder |
| 3DS user data | `/home/pi/.local/share/borked3ds-emu` |
| Background music (MP3 files) | `/home/pi/RetroPie/retropiemenu/imp/music/bgm/A-SIDE` |
| Game lists, favourites, pictures and videos | `gamelist.xml` files and `media` folders next to the games, `/opt/retropie/configs/all/emulationstation/gamelists` and `collections` |
| RetroArch overlays | `/opt/retropie/configs/all/retroarch/overlay` |
| My MAME build (LTO + PGO) | the `.7z` package and `install_mame_pgo.sh` |
| Passwords and API keys | a password manager |

## Diagrams

### Case
![Case, outside](docs/images/2-case-outside.png)
![Inside the case](docs/images/3-inside-the-case.png)

### Wiring
![GPIO wiring](docs/images/4-gpio-wiring.png)
![Audio path](docs/images/5-audio-path.png)
![Teensy LC](docs/images/6-teensy-lc.png)
![Gamepad boards, solder side](docs/images/8-gamepad-boards.png)

### Parts
![Parts and software](docs/images/7-parts-and-software.png)

## Credits

[RetroPie](https://github.com/RetroPie/RetroPie-Setup) and its [EmulationStation](https://github.com/RetroPie/EmulationStation), [RetroPie-Extra](https://github.com/Exarkuniv/RetroPie-Extra), [Borked3DS-rpi](https://github.com/DTEAM-1/Borked3DS-rpi), [Color TV-Game Simulator](https://github.com/d-cglt/color-tv-game-simulator), [Sunshine](https://github.com/LizardByte/Sunshine), [Moonlight](https://moonlight-stream.org) and [IMP](https://github.com/RapidEdwin08/imp) by RapidEdwin08 (the background music is a light, fixed version of it) and [ES-X](https://github.com/Renetrox/EmulationStation-X) by Renetrox (format of the language files). The Teensy sketch started from Porta Pi Ultra Controls. The cut button boards were inspired by the [Portaberry Pi Ultra build log](https://imgur.com/a/portaberry-pi-ultra-build-log-rev-2-control-date-1-13-2017-0SBGt).

Third-party scripts keep their own licences. This repository contains no game, BIOS, firmware or console key, and no link to any.
