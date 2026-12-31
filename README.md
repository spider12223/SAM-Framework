# S.A.M Framework

**Support All Mods: a modding framework for [Barony](https://store.steampowered.com/app/371970/Barony/).**
Make classes, races, items, spells, monsters and whole new game modes, without touching the game's C++ code.

[Download](https://github.com/spider12223/SAM-Framework/releases/latest) ·
[Mod Builder](https://spider12223.github.io/SAM-Framework/) ·
[Function reference](docs/function-reference.md) ·
[Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3763844472)

| | |
|---|---|
| ![A gauntlet casting three fireballs](docs/images/cast.jpg) | ![A window where a player builds a spell out of runes](docs/images/spell-builder.jpg) |
| **Your own magic.** [Runeweaver](https://steamcommunity.com/sharedfiles/filedetails/?id=3863866446) is a S.A.M mod in which players build spells out of 82 runes. | **Your own windows.** Buttons, item boxes, tooltips and pictures, for mouse and controller. |
| ![Barony seen from straight above, with a boss and spider webs](docs/images/from-above.jpg) | ![The class editor of the Mod Builder](docs/images/mod-builder.jpg) |
| **Your own way to play.** The same dungeon as a top-down game (new in 3.20.0). | **No code needed to start.** The Mod Builder runs in your browser and exports a finished mod. |

## Install it

You need Barony on Steam. Subscribing on the Workshop alone does not install S.A.M, because Steam cannot replace a game's program.

1. Close Barony.
2. Download [SAM_Framework_Installer.exe](https://github.com/spider12223/SAM-Framework/releases/latest/download/SAM_Framework_Installer.exe) and run it.
   It finds your game and keeps your original `barony.exe` as `barony_vanilla.exe`.
3. Start Barony, click **Play Modded Game** and load the mods you want.

**Linux, Steam Deck and Mac** (new in 3.21.0, unreleased): close Barony, open a terminal (on a Deck: Desktop Mode, Konsole) and paste

```
curl -fsSL https://github.com/spider12223/SAM-Framework/releases/latest/download/install.sh | bash
```

It keeps your original game too, and the same line updates S.A.M. Mods go into `~/.barony/mods`; Workshop mods are found by themselves.
To go back, put ` -s -- --uninstall` at the end of the line.

Windows warns about the installer because it is not signed. Its [source](installer/) is in this repository.
To go back, delete `barony.exe` and rename `barony_vanilla.exe` to `barony.exe`, or let Steam verify the game's files.

With no mods loaded, S.A.M does not change the game's rules.

## Why not just change the game's code?

Barony is open source, so you can also build your own version of the game. That works, but:

| | Your own build of the game | A S.A.M mod |
|---|---|---|
| Two mods at once | no, there is only one `barony.exe` | yes |
| What you write | C++, and you need the game's build tools | JSON, Lua, JavaScript or TypeScript, or no code in the Mod Builder |
| What players get | a program from a stranger | text, pictures and sounds; scripts run in a sandbox |
| When Barony updates | you merge and build again | S.A.M is updated once for everybody |
| Limits | none | what S.A.M offers; [tell us](https://github.com/spider12223/SAM-Framework/issues) what is missing |

## Make your first mod

**Without code:** open the [Mod Builder](https://spider12223.github.io/SAM-Framework/), make a class, click export, and unzip it into Barony's `mods` folder.

**With code:** a mod is a folder.

```
my_mod/
  mod.json               what is in the mod
  classes/monk.json      what your class is: stats, skills, starting gear
  classes/monk.lua       what it does (.js and .ts work too)
```

```lua
-- Every third kill heals you.
local kills = {}

function on_event(event)
  if event.name == "player.on_kill" then
    local p = event.player
    kills[p] = (kills[p] or 0) + 1
    if kills[p] % 3 == 0 then
      sam_heal(sam_get_player_uid(p), 10)
      sam_message(p, "You feel better.")
    end
  end
end
```

[Getting started](docs/getting-started.md) takes you from an empty folder to a class you can play.

## Learn from these

| Example | What it shows |
|---|---|
| [CardChooser](examples/CardChooser) | three cards at every level up, pick one |
| [EndlessMode](examples/EndlessMode) | keep going below the last floor |
| [TownHub](examples/TownHub) | a town between the floors |
| [WaveArena](examples/WaveArena) | a whole wave survival mode with its own walls, skies, bosses and a merchant |
| [RuneForge](examples/RuneForge) | your own buttons inside the game's inventory |
| [TopDown](examples/TopDown) | the game from above, in about 50 lines (new in 3.20.0) |
| [HelloTest](examples/HelloTest) | the smallest mod that tests itself |

## Guides

- **Start:** [getting started](docs/getting-started.md), [scripting](docs/scripting-reference.md), [every function and event](docs/function-reference.md), [every JSON field](https://spider12223.github.io/SAM-Framework/docs/schema-reference.html)
- **Worlds:** [maps, towns, walls and skies](docs/worlds-and-assets.md), [2D games](docs/2d-games.md), [loot and shops](docs/loot-and-shops.md), [game speed](docs/game-speed.md)
- **Looks and sound:** [your own models](docs/custom-models.md), [sounds and music](docs/sounds-and-music.md), [the game's own sounds](docs/vanilla-sounds.md)
- **Friends and companions:** [multiplayer](docs/multiplayer.md), [party and lobby](docs/party-and-lobby.md), [items of allies](docs/ally-items.md)
- **Finish it:** [settings and keys](docs/mod-settings.md), [tinkering recipes](docs/tinkering-recipes.md), [testing your mod](docs/testing-mods.md)

Your editor can complete and check your files while you type. The Mod Builder adds the `$schema` line for that by itself, and
[`sam.d.ts`](workshop_upload/sam.d.ts) does the same for TypeScript.

## What S.A.M promises

- **Scripts are boxed in.** They cannot reach your files, the internet or other programs. Memory and time are limited, so an endless loop stops the script and not the game.
- **One mistake does not end the run.** A failing call is skipped, and `sam_log.txt` says what was wrong and in which line.
- **Online play is part of every function.** The [reference](docs/function-reference.md) says for each one which machine runs it, and the game enforces that.
- **Saves survive changed mods.** Items, classes, races and spells are saved by name, not by number.
- **It is tested in the real game.** The mods in [tests/](tests) start Barony by themselves, play, and check the result, alone and with two players online.

## Work on S.A.M itself

[CONTRIBUTING.md](CONTRIBUTING.md) explains where things live, how to add a function and what to check before a pull request.
The game with S.A.M's changes is in [Barony-SAM](https://github.com/spider12223/Barony-SAM).

Made by [spider12223](https://github.com/spider12223) (SAMBOSA), with AI assistance.
[RumpleIVSkin](https://github.com/RumpleIVSkin) made the party members, lobby cards, items and gear of allies, tactics, nametags,
colours, speech bubbles, and the companion moves (3.14.0, 3.16.0 and 3.19.0).

## License

S.A.M's own code, schemas, website and docs are under the [MIT License](LICENSE).

Barony is made by [Turning Wheel LLC](https://github.com/TurningWheel/Barony), and its source code is under the BSD 2-Clause License. The
`barony.exe` in our releases is built from that source with S.A.M's changes. It holds none of the game's art, sound or
maps, so you need to own Barony to play. All notices are in [NOTICE.txt](NOTICE.txt).
