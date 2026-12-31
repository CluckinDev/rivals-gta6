# Rivals

**Gang members who survive you, or beat you, remember it and come back.**

A single-player mod for GTA VI on PC.

<!-- Screenshots go here -->

> **Work in progress.** It is playable, but some things are not solved yet. See [Still to fix](#still-to-fix).

Leave a gang member alive after a real fight, or let one take you down, and they become someone: a name, a face, a temper and a reputation. Then they come looking for you.

The rules, names and nicknames are adapted from [Perpetuity](https://github.com/wShimp/Perpetuity) by wShimp and contributors. This is a lighter take on it, without any added HUD.

## Features

- They come on foot or by car, alone or with up to three men. If you are driving, they chase you.
- Reputation decides their weapons, from fists to heavier guns. The weapon of a dead rival keeps their name when you pick it up.
- Each one has a strength and a weakness. You find out by fighting them.
- The map is your file on them: hover over their icon to see what you know.
- A beaten rival gives up, hands raised. The game's own actions let you spare or humiliate them, and your Criminal Profile follows.
- The same rival keeps the same face, hair and clothes.
- Each game save has its own rivals (on Linux). Nothing happens during missions.

To know which save is loaded, the mod reads the names in the game's save folder and PengVIn's own log. It never writes there and sends nothing anywhere.

## Requirements

- GTA VI **1.0.2.1**. Other versions are not supported.
- [VISE](https://github.com/letilav0/VISE). Developed with a lightly modified 0.9.5, and not tested yet with the standard version.
- Linux with **PengVIn**. For Windows, see below.

## Install

### Linux (PengVIn)

1. Download `rivals-0.29.11-pengvin.zip` from the **Releases** page.
2. Extract the `rivals` folder into PengVIn's `mods` folder, usually `~/.local/share/PengVIn/mods`.
3. Turn on VISE and Rivals in PengVIn, then restart the game.

### Windows

**Experimental: not tested yet.** The rivals themselves are made of VISE scripts, and VISE runs on Windows, so they should work. A small part of the mod is a native Linux module, and these things need it:

| | Windows |
|---|---|
| Rivals: how they appear, fight, give up, level up and come back | Should work |
| Their look, their cars, the weapon that keeps their name | Should work |
| Rivals remembered after you quit the game | Should work, but with **one list shared by all your game saves** |
| Their name when you aim at them | The game's own "Stranger" stays |
| "Spare" on a rival who gives up | The game's own "Greet" stays, and does the same thing |
| Your file on them when you hover over the map icon | Shorter |

1. Download `rivals-0.29.11-vise-scripts.zip` from the **Releases** page.
2. Extract it into the folder that already holds VISE's `scripts` folder, and let the folders merge.

If you try it on Windows, please open an issue to say how it went.

## Settings

Settings are at the top of the scripts. The names and comments in the code are in French.

- `rivals/scripts/lib/rivals_rules.luau`: Most of the rules: how rivals appear, level up and come back.

## Still to fix

- The map icons and filter have only been checked with a modified VISE.

If you solve one of these, a pull request is very welcome.

## Known limits

- Up to five hostile rivals per save.

## Build from source

`./build.sh` compiles the small native module with any C compiler and puts the archives in `dist/`.

## Make it yours

Fork it, take it apart, fix what bothers you, or use it as the starting point for your own mod. You do not need to ask. The licence only asks that you keep the credits and share your version's source under the same terms.

## Credits

- [Perpetuity](https://github.com/wShimp/Perpetuity) (MIT): rules, gangs, names and nicknames, by wShimp and Perpetuity contributors
- The Contractor, Leonida Patrol and ofhorse: how to read a character's clothes and put them back
- PengVIn (GPL-3.0): `pengvin_mod.h`, the mod interface
- [VISE](https://github.com/letilav0/VISE) by letilav0 (MIT): the script engine this mod runs on

Vibe-coded with Claude, tested in the game by hand.

## Licence

[GPL-3.0-or-later](LICENSE). Third-party notices are in [`licenses`](licenses).

This is an unofficial fan project, not affiliated with Rockstar Games or Take-Two Interactive. It contains no game files.
