# JCB Digger — v1.3 (2027 Hi-Res & BBC Micro Edition for macOS)

A native macOS port of **JCB Digger**, Jonathan Griffiths' 1984 Acornsoft classic for the BBC Micro. Play it with new 3D-rendered artwork, or press **F12** at any time for the authentic 1984 BBC Micro look and sound.

![JCB Digger title screen](docs/00_title.png)

**[Download the latest version](https://github.com/Redbreva/JCB_Digger/releases/latest)** · **[User Guide (PDF)](JCB_Digger_UserGuide.pdf)**

## The game

You drive a JCB digger around an island overrun with bushes, gravel, thistles and eight wandering **Meanies**. There are two jobs to do:

1. **Clear the rough ground.** Lower the front shovel and drive over it until only grass is left.
2. **Get rid of the Meanies.** Dig a pit with the backhoe, wait for one to fall in, then fill in the hole. Or scoop one up in the shovel and tip it into the sea.

Clear the whole island for a 1,000-point bonus and a move to the other island. Deal with all eight Meanies and you go up a stage, where the next ones can cross more kinds of ground. You start with three lives and earn an extra one at 1,500 points.

## What's New in v1.3

- **The best three scores are on the title page**, with the pages for the high scores, controls and briefing listed below them.
- **A new BBC Micro title page**: block lettering over an island with the digger and Meanies at work.
- **A clean start**: the controller button that starts a game no longer also works the shovel.

## What Was New in v1.2

- **The game starts in the BBC Micro picture the first time** you play, in place of Hi-Res. After that it starts in whichever you last chose with `F12`, as before; a choice you have already saved is kept.

The game is unchanged.

## Gallery

| Island 1 in Hi-Res | A trapped Meanie |
|---|---|
| ![Island 1 in Hi-Res](docs/01_gameplay_hires.png) | ![Digging, with a Meanie trapped in a pit](docs/02_digging_hires.png) |
| **BBC Micro mode (F12)** | **Controls (F6)** |
| ![The same scene in BBC Micro mode](docs/03_bbc_micro.png) | ![Controls page](docs/04_controls.png) |
| **Map View (F9) in Hi-Res** | **Map View (F9) in BBC Micro mode** |
| ![Map of the whole island in Hi-Res](docs/06_map_hires.png) | ![Map of the whole island in BBC Micro mode](docs/07_map_bbc.png) |

## Features

- **Two editions in one:** switch between 2027 Hi-Res and 1984 BBC Micro MODE 2 while you play.
- **Hi-Res artwork:** 3D-rendered digger, Meanies, plants and pits, on an island with textured grass, sandy shores and breaking surf.
- **Map View:** see the whole island, the digger and every Meanie at once while the game pauses.
- **Sound to match:** stereo effects and music in Hi-Res, chip-style sound in BBC Micro mode.
- **Controller support:** DualSense and Xbox, with rumble. The game pauses if the controller disconnects.
- **Top Eight Diggers:** a high-score table that is saved between games.

## Installing

You need an Apple Silicon Mac with macOS 14 or later.

1. Download the `.dmg` from the [latest release](https://github.com/Redbreva/JCB_Digger/releases/latest) and open it.
2. Drag **JCB Digger** to **Applications**.
3. The app is not notarised by Apple, so macOS may block it the first time. If it does, open **System Settings > Privacy & Security** and choose **Open Anyway**.

## Controls

| Action | Keyboard | PlayStation / Xbox |
|---|---|---|
| Drive | Arrow keys, `W` `A` `S` `D`, or `Z` `X` `:` `/` | D-pad or left stick |
| Shovel: clear, fill or scoop | Hold `Shift` or `E` | Hold Cross / A, or Square / X |
| Backhoe: dig a pit | Tap `Space` three times | Tap Circle / B, R1 / RB, or R2 / RT |
| Start | `Space`, `Return` or `F1` | Cross / A |
| Pause | `P`, `Delete`, `Esc` or `F2` | Options / Menu |
| Map View | `F9` | — |
| Sound, music | `F3`, `F4` | — |
| Hi-Res or BBC Micro | `F12` or `G` | — |
| Full screen | `F10` | — |
| End game | `F11` | — |

To play with a controller, press **F8** on the title or pause screen.

## Building from source

You need Xcode or the Swift 5.10 (or later) toolchain. The shared [BBCGameKit](https://github.com/Redbreva/BBCGameKit) package is fetched automatically.

```zsh
./run_tests.sh          # run the unit tests
./bundle_app.sh         # build and sign JCB Digger.app
./package_release.sh    # also make the .dmg, .zip and checksums
```

Everything is built in `~/Developer/Builds/JCB_Digger`. Set `JCB_BUILD_DIR` to use another folder.

| Folder | Contents |
|---|---|
| `Sources/JCBDiggerCore` | Game rules and the original sprite and map data |
| `Sources/JCBDiggerApp` | The Mac app: display, sound, controls and Hi-Res artwork |
| `Tests` | Unit tests |
| `assets` | Hi-Res sprite sheets and the Blender model of the digger |
| `tools/hires_sprites` | Blender and Python scripts that made the Hi-Res artwork |
| `docs` | Screenshots and the User Guide source |

## Credits

- **Original game:** *JCB Digger* (1984) by **Jonathan Griffiths**, published by **Acornsoft**.
- **Source and data:** built from the annotated 6502 disassembly in [JCB_Digger_BBC_Disassembly](https://github.com/Redbreva/JCB_Digger_BBC_Disassembly).
