# Live game videos in the system carousel

In the EmulationStation system carousel, the videos of the system's own games play one after another behind the mascot, the console picture and the logo:

- full screen, semi-transparent (55 %), so the blue flames of [cygnus-blue-flames](https://github.com/DTEAM-1/cygnus-blue-flames) stay visible;
- silent, so the [background music](../background-music/README.md) keeps playing;
- 6 seconds per video, then a 2-second crossfade to the next one, each video starting at a random point;
- the **best rated games come back more often**;
- the **name of the game** at the top left, in white, full, on up to 3 balanced lines, fading with its video. **Off by default**: turn it on in the EmulationStation menu, **UI Settings > Game name on carousel videos**;
- the **Favorites**, **Last Played** and **All Games** collections play their own games;
- a system without videos keeps the normal theme, and a damaged video is skipped.

Nothing is prepared in advance: the videos are read live from the game lists, so a new game, video or rating counts right away. Nothing plays in game lists, menus or games, or while the carousel is moving.

## Install

The stock EmulationStation of RetroPie cannot play videos in the system carousel, so the installer rebuilds it with a patch, then makes a copy of the theme with the videos added. From SSH, without `sudo`, EmulationStation closed (Start, Quit):

```bash
git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
bash Pi5_Handheld_system/carousel-videos/install.sh
```

It takes about 15 minutes on a Pi 5. Then start EmulationStation: the theme **cygnus-bleu-flammes-video** is selected.

| Command | What it does |
|---|---|
| `bash install.sh` | install, or update after a RetroPie update of EmulationStation |
| `bash install.sh theme` | only refresh the theme: new systems and icons of cygnus-blue-flames, in a few seconds, no rebuild |
| `bash install.sh remove` | back to the original EmulationStation and theme |
| `bash install.sh status` | show what is installed, change nothing |

What the installer does:

1. Keeps a copy of the current EmulationStation in `/opt/retropie/supplementary/emulationstation.before-video`, once. It is never overwritten, and `remove` puts it back.
2. Downloads EmulationStation with RetroPie-Setup, applies [`cygnus-video.patch`](cygnus-video.patch), builds and installs it. It installs only after a successful build, and puts the copy back if the install step fails.
3. Updates `cygnus-blue-flames` (`git pull`, also when it was installed by RetroPie-Setup in `/etc/emulationstation/themes`; downloads it if missing), copies it again into `~/.emulationstation/themes/cygnus-bleu-flammes-video`, adds the video playlist to its `common.xml`, and selects it. The copy is made fresh each time, so it always has the systems and icons of the original; the values you changed in its `<videoplaylist>` block are kept.

A RetroPie update of EmulationStation replaces the patched one: the theme still works, without the videos. Run `install.sh` again to get them back.

EmulationStation uses the copy, not the original: after a theme update, run `bash install.sh theme` so the new systems and icons show up.

## Settings

At the end of `~/.emulationstation/themes/cygnus-bleu-flammes-video/common.xml`, in the `<videoplaylist>` block. Restart EmulationStation after a change. These values are kept when the installer runs again.

| Setting | Default | Meaning |
|---|---|---|
| `opacity` | 0.55 | opacity of the video layer, 0 to 1 |
| `clipDuration` | 6 | seconds each video stays alone on screen |
| `fadeDuration` | 2 | seconds of crossfade between two videos |
| `ratingBoost` | 2 | higher = the best rated games come back more often |
| `ratingBase` | 0.15 | chance kept by the lowest rated games |
| `unratedRating` | 0.5 | rating used for games without one |
| `scanlines` | 0.12 | darkness of the scanlines, 0 = none |
| `showName` | true | name of the game over its video, when the menu switch is on (off by default) |
| `namePos` | 0.02 0.017 | top left corner of the name, as a part of the video box |
| `nameWidth` | 0.45 | width of a line, as a part of the video box width |
| `nameLines` | 3 | lines used before a line grows longer (the name is never cut) |
| `nameFontPath`, `nameFontSize` | Titillium Web Regular (same as the bottom bar), 0.046 | font, size as a part of the screen height |
| `nameColor` | FFFFFF | color of the name |
| `nameShadow` | 0.7 | darkness of the soft shadow, 0 = none |
| `pos`, `size`, `zIndex` | full screen above the bottom bar, 5 | where the video goes, and in front of what |

Weight of a game in the draw = `ratingBase + ratingBoost × rating²`, with the game list rating from 0 to 1. With the defaults, a 5-star game is picked about 9 times as often as a 1-star game, and 3 times as often as a game without a rating. EmulationStation stores `0` for games that were never rated: they count as unrated.

## Other themes

The patch adds one theme element, `videoplaylist`, usable in the `system` view of any theme. Put it inside a `feature` block, so that a standard EmulationStation skips it instead of refusing the whole theme:

```xml
<feature supported="videoplaylist">
    <view name="system">
        <videoplaylist name="playlist" extra="true">
            <pos>0 0</pos>
            <size>1 1</size>
            <opacity>0.5</opacity>
            <zIndex>5</zIndex>
        </videoplaylist>
    </view>
</feature>
```

## How it works

| Part | Role |
|---|---|
| `SystemVideoPlaylistComponent` | new: picks the videos, runs two VLC players in turn, draws the crossfade and the game name |
| `GuiMenu`, `Settings` | the **Game name on carousel videos** switch in UI Settings (`CarouselVideoName`, off by default) |
| `SystemView` | starts the playlist of the system in focus once the carousel stops, stops it everywhere else |
| `ThemeData` | the `videoplaylist` element and feature, and the fixed `video` element in the system view |
| `VideoVlcComponent` | random start point, crop instead of stretch, no sound, alpha fade, detection of unplayable files |
| `ViewController` | sends `system-select` / `game-select` each time the carousel or a game list is shown, also with left/right between game lists, so that [Background music](../background-music/README.md) follows every move |

While one video plays, the next one is opened, seeked to a random point and decoded off screen, so the crossfade starts on a real picture. Decoding runs in VLC's own threads; stopping a video is done on EmulationStation's background cleanup thread. The crossfade is exact: the two videos mix as `t × B + (1 − t) × A` at the chosen opacity over the theme background, with no dip to black.

Measured while testing, with a crossfade every 1.7 seconds: EmulationStation spent on average 1.1 ms per frame (0.3 ms without videos) and at most about 5 ms, when a new video starts. A frame at 60 frames per second has 16.7 ms.

The patch is written for the `stable` branch of [RetroPie/EmulationStation](https://github.com/RetroPie/EmulationStation), the one RetroPie-Setup installs.
