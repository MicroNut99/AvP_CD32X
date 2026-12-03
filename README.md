# AvP 32X - a 14 MB MD+ template for the Mega EverDrive PRO

A skeleton for **Alien vs Predator 32X** (or any 32X game) on the **Mega EverDrive PRO with the 32X, no
Sega CD**: a 14 MB cart, music played by MD+ from the SD card, the save kept on the SD card, and a pause menu.
Everything works except the game itself - its source is not here, so `game/placeholder/` stands in for it.
The game's source goes in `game/`; the rest is already done.

Tested in ares (MicroNut99/ares_android, EverDrive model, 2 Dec 2026): the menu, MD+ tracks played and stopped,
banks 1 and 27 mapped and read, the save and the menu's settings kept across two starts. Not yet run on the console
as a template; each piece of it was taken from builds that were (docs/reference).

## Quick start

```
make                                     # build/Template.32X - the placeholder game
python3 tools/mktones.py build/wav 3     # three test tracks (tones, no game data)
make music WAVS="build/wav/*.wav"        # build/Template.cue + Template.bin
```
Copy `Template.32X`, `Template.cue` and `Template.bin` to the same folder on the SD card and start the .32X.
The .cue of the same name beside it is what turns MD+ on. START opens the menu.

## Putting the game in

1. Make `game/avp/` (any name). Put the SH2 sources there (`.c`, `.s`; all of them are built).
2. Provide the two functions of `game/game.h`: `game_main()` (the master SH2, never returns) and
   `game_secondary()` (the slave, never returns; declare it `RAMCODE` so it runs from SDRAM).
3. List the data in `game/avp/data.txt`: one line per file, `bank offset file` - banks 1-27, 512 KB each.
4. `make GAME=avp NAME=AvP TITLE="ALIEN VS PREDATOR"`, then `make music NAME=AvP WAVS="music/*.wav"`.

The AvP 32X ROM's 68000 commands (its own numbers, sent through COMM0: what each one is and where it is in the
ROM - [docs/03_TZAR_FINDINGS.md](docs/03_TZAR_FINDINGS.md); the whole list - [docs/04_AVP_68K_COMMANDS.md](docs/04_AVP_68K_COMMANDS.md)), and what replaces them (`sh2/cart.h`):

| The AvP 32X ROM | The template |
|---|---|
| command 8 (bank switch) | `cart_map(window, bank)` - windows 1-7, banks 0-27; the data is at `CART_WINDOW(window)` |
| commands 30 / 31 (save read / write) | `save_read(offset, buf, len)` / `save_write(...)` - bank 31, on the SD card |
| music (.ST files) | `mdp_play(track, repeat)` / `mdp_stop()` - CD tracks 2+ of the .cue |
| palette writes to 0x20004200 | `pal_set()` / `pal_set_all()`, shown by `screen_flip()` in the vertical blank |
| pad | `pad_read()` (32x.h `SEGA_CTRL_*`) |
| pause / options | `menu_run(title, items, n)` (`sh2/menu.h`) |

The 68000 side (`md/md_main.s`) is complete: it serves those commands, reads the pad and does everything that
needs the cart's registers. It needs no changes. A game that keeps its own 68000 program must follow the rules
in docs/02.

## What's in it

| Path | What |
|---|---|
| `md/md_main.s` | the 68000 program: bank switching, MD+, the save, the pad |
| `sh2/cart.c/.h` | the SH2 side of those, and the palette copy |
| `sh2/menu.c/.h`, `sh2/text.c/.h` | the pause menu (from Metal Slug CD32X) and text on the 32X screen |
| `sh2/start.c`, `crt0.s`, `marshw.*`, `32x.h`, `mars-ssf.ld` | start-up and the 32X hardware library (from D32XR / Chilly Willy) |
| `game/placeholder/` | the stand-in game - replace it |
| `tools/mkrom.py` | the 14 MB ROM: banks, the SSF header, save RAM declared, the MD+ hole kept free |
| `tools/mkmusic.py`, `make_mixed_cd2.py`, `mktones.py` | the MD+ .cue/.bin from WAVs; test tones |
| `docs/01_TEMPLATE.md` | how it works: the memory map, the commands |
| `docs/02_RULES.md` | the console's rules for the EverDrive PRO, 32X and MD+ |
| `docs/03_TZAR_FINDINGS.md` | the findings in the AvP 32X ROM, and what was done about them |
| `docs/04_AVP_68K_COMMANDS.md` | all 48 of the AvP 32X ROM's 68000 commands |
| `docs/reference/` | MD+ and SD-card findings from other CD32X games (BootCamp, Dracula X, Metal Slug, Rayman) |
| `archive/` | the earlier patches to the AvP 32X ROM (the MD+ build of it) |

## Toolchain

- SH2: sh-elf GCC (`GENDEV=/path`, default `/opt/shelf`; `$(GENDEV)/bin/sh-elf-gcc`). Built with
  `-ffreestanding`: no newlib needed (`sh2/libc.c`).
- 68000: GNU binutils for m68k (`M68K=m68k-elf-` or the default `m68k-linux-gnu-`).
- Python 3 for the tools.

No game data is in this repository, and none goes in it: no ROMs, music, pictures or saves.
