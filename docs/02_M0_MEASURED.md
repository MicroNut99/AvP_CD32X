# 02 - M0: what was measured (2 Dec 2026)

All of it is on the reference: Joshua-1248's PC port at `0be20a1`, built here with GCC 13 (`avp_pc`), run headless
under Xvfb with the owner's `AVP.jag` (SHA-256 `b31ca5c2...`, checked). It ran the title menu and, with
`debug_mode_immediate_in_game=1` in `settings.cfg`, the first Marine level.

## The game's program (src/game, the Jaguar 68000 program as C)

| | x86-64 GCC -O2 | SH (GCC 13, `-m4-nofpu -mb -Os`, as a stand-in for SH2) |
|---|---|---|
| code | 240 KB | **103 KB** |
| zeroed data (bss) | 253 KB | 237 KB |
| initialised data + constants | 10 KB | ~6 KB |

- The SH figure is SH4 code without the FPU, big-endian; SH2's instruction set is close but not the same (no
  `shad`/`shld`), so take it as +-10 %. The SH2 compiler (sh-elf GCC) is on the owner's PC, not here.
- **The bss is the PC port's, not the Jaguar's.** 161 KB of it is `saved_levels` (every level's creatures, kept for
  a return visit), and 46 KB `level1amps` (300 creatures): both are swollen by the PC port's enemy-health fields
  (`new/gameplay_enhancements`). The Jaguar's own record sizes - 48 bytes a creature (`amp.c`'s header), 8 bytes a
  saved placement - give 14.4 KB and 36 KB. With the two 8 KB maps (`collmap`, `objmap`) and the rest, **the game's
  own RAM is about 75-80 KB**. M1 builds the C without the PC's enhancement includes and measures it.
- The 32X has 256 KB of SDRAM. Code (103 KB) + data (~80 KB) fits with ~70 KB left for the picture's work - tight;
  the game's code can run from the cart instead (it runs 10 times a second, see below), keeping SDRAM for the data
  and the renderer.

## Timing

- **The simulation runs at 10 Hz** (`pc_main.c`: "the original 10 Hz simulation"); the PC port draws in between
  with interpolation. On the 32X the picture rate and the game rate are separate too.
- The screen is **320 x 228** (`include/maze.h`); walls are 128 texels tall (`AVP_WALL_SIZE`).
- **The game C's time per tick is small.** callgrind, 240 s of the first Marine level with the player standing
  still and the creatures active (`chase_player` 180,208 calls): `UpdateAMPs` ran 2,195 times for 28.9 M x86
  instructions, **13,200 a tick** with all the creature work under it. Counting 2-3 SH2 instructions per x86 one and
  ~2 cycles each, that is 50-80 k cycles a tick, **0.5-0.8 M cycles a second at 10 Hz: 2-3 % of one SH2** (23 MHz).
  `UpdatePlayer` is folded into `main` by the compiler and not separable here; M1 measures the whole tick on the
  host build. The picture is everything: the PC renderer took 85 % of the run (it draws at high resolution, so its
  numbers say nothing about the 32X).

## The data (unpacked from AVP.jag by the PC port's cache)

| | records | packed in the ROM | unpacked |
|---|---|---|---|
| JPEG wall / picture panels (JP80 / JP90) | 101 | 664 KB | 128 x 128 panels: ~2.4 MB as the Jaguar's 16-bit CRY, ~1.2 MB at 8 bits |
| GZIP records (mazes, tables, pictures) | 103 | - | 2.4 MB |
| plain records | 36 | - | 10 KB |
| AAF (the creatures' animations) | 63 | - | 1.4 MB |

The 15 mazes are 64 x 64 cells (32,776 bytes each unpacked). Everything unpacked is about 5-6 MB: the EverDrive's
14 MB (pages 0-6) holds all of it at 8 bits, with no CD needed for data.

## Open in M0

- The whole tick (player included) on the M1 host build, and with the player moving and fighting.
- The Jaguar's colours are CRY (16-bit, with an intensity for the distance shading); the 32X draws 8-bit through a
  256-colour palette. How many colours the panels and creatures need, and how the distance shading becomes
  palette tables (as Doom 32X's light levels), is M1's first design question.
- Which panels a level uses (what has to be at hand per level).
