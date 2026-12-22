# EmulationStation in French

The stock EmulationStation of RetroPie only speaks English. This adds a **LANGUAGE** choice at the top of **Main menu > UI settings**, and a complete French translation:

- every menu, message and the help bar at the bottom of the screen;
- the game list labels (rating, release date, players...);
- the RetroPie menu entries: Audio, Bluetooth, RetroPie Setup... and the entries of this repository, **Wireless display** (Écran sans fil), **Bluetooth headphones** (Écouteurs Bluetooth) and **Background Music** (Musique de fond);
- the blue menus of Wireless display and Bluetooth headphones, and the boxes of Background Music, which follow the language chosen in EmulationStation.

Game names, system names and your game lists are never translated or changed.

The idea and the file format come from [ES-X by Renetrox](https://github.com/Renetrox/EmulationStation-X), a fork of EmulationStation for RetroPie. Its other language files (German, Spanish, Italian, Portuguese...) can be copied into the same folder: they appear in the list and translate what they know.

## Install

From SSH, without `sudo`, EmulationStation closed (Start, Quit):

```bash
git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
bash Pi5_Handheld_system/language/install.sh
```

It takes about 15 minutes on a Pi 5, then EmulationStation starts in French.

| Command | What it does |
|---|---|
| `bash install.sh` | install, or update after a RetroPie update of EmulationStation |
| `ES_LANG=en bash install.sh` | install, but keep the interface in English |
| `bash install.sh remove` | back to the English-only EmulationStation |
| `bash install.sh status` | show what is installed, change nothing |

What the installer does:

1. Copies `fr.ini` into `/opt/retropie/configs/all/emulationstation/lang/` (also `~/.emulationstation/lang/`).
2. Keeps a copy of the current EmulationStation in `/opt/retropie/supplementary/emulationstation.before-language`, once.
3. Downloads EmulationStation with RetroPie-Setup, applies [`es-language.patch`](es-language.patch), and also [`../carousel-videos/cygnus-video.patch`](../carousel-videos/cygnus-video.patch) when the [carousel videos](../carousel-videos/README.md) are installed, builds and installs it. It installs only after a successful build, and puts the copy back if the install step fails.
4. Writes the Background Music entries of the RetroPie menu in English, so that EmulationStation can translate them, and selects French.

The carousel videos installer does the same the other way round: it keeps the language patch when it rebuilds EmulationStation.

A RetroPie update of EmulationStation replaces the patched one: everything is in English again, nothing breaks. Run `install.sh` again.

## Change the language

**Start > UI SETTINGS > LANGUAGE** (in French: **RÉGLAGES DE L'INTERFACE > LANGUE**), first line. Leave the menu: EmulationStation asks to restart. The menus translate right away; the restart refreshes the menus that were already open.

## Will it slow EmulationStation down?

No. In English no file is read and every text is returned as it is: the screens are identical, pixel for pixel, to the stock EmulationStation, apart from the new LANGUAGE line. In French, texts are looked up once, when a menu opens, never while the screen is drawn. The settings keep their English values (`fade`, `detailed`...), so going back to the stock EmulationStation is safe.

A missing, damaged or wrong language file never stops EmulationStation: unknown texts stay in English, lines over 2000 characters and files over 1 MB are ignored.

## Edit or add a translation

`/opt/retropie/configs/all/emulationstation/lang/fr.ini` is plain text, one line per text:

```ini
[META]
NAME=Français

[MENU PRINCIPAL]
MAIN MENU=MENU PRINCIPAL
%1 GAMES AVAILABLE=%1 JEUX DISPONIBLES
```

- left of `=`: the English text, as EmulationStation shows it; capitals and spaces do not matter;
- right of `=`: the translation; `\n` is a line break, `%1` and `%2` are numbers or names filled in by EmulationStation;
- `[SECTIONS]` and lines starting with `#` are only there to keep the file tidy.

EmulationStation puts most menu texts in capitals but does not handle accents (é stays é): where it uses capitals, write the translation in capitals, accents included (É, È, À...).

A RetroPie menu entry that is not in the file keeps its name. To add one, copy its English name and description from `gamelists/retropie/gamelist.xml` into the `[MENU RETROPIE]` section. To keep **Background Music** in English inside the French menu, delete its line.

Another language: copy `fr.ini` to `<code>.ini` (`de.ini`, `es.ini`...), change `NAME=` and the translations, restart EmulationStation.

## How it works

| Part | Role |
|---|---|
| `LocaleES` (new, es-core) | reads `lang/<code>.ini`; `tr()` returns the translation, or the English text when there is none |
| menus, buttons, help bar, message boxes | translated where every one of them is built, so no menu is forgotten |
| option lists | only the label is translated; the value saved in `es_settings.cfg` stays in English |
| RetroPie menu | names and descriptions of the `retropie` system are translated when shown; game systems never are |
| `GuiMsgBox` | the B button still answers NO when the buttons read OUI / NON |
| `UI SETTINGS` | the LANGUAGE line; a change reloads the game lists and offers a restart |
| `es_settings.cfg` | one new line, `<string name="Language" value="fr" />`, ignored by the stock EmulationStation |
