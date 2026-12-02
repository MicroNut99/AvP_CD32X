# rtest - the renderer test (RT3)

The go / no-go test for the new port (docs/01): before any of the game is ported, is a renderer written for the 32X
clearly faster than Tzar's ROM (12-13 pictures a second on DETAIL HIGH, 15 on LOW, ares with the console timing)?

It draws the Jaguar game's first Marine level from the user's `AVP.jag` - its maze, wall and floor/ceiling
textures, its distance shading - with both SH2s, and turns the camera through four places (two halls, two
corridors). Walls and textured floors/ceilings only: no creatures, HUD, game logic or sound yet.

## Build

```
# 1. the reference PC port (tools/fetch_avppc.sh) built once; then the dumper, linked against its objects:
#    see tools/avp_dump.c's header. It writes the panels, mazes and wall/floor tables of AVP.jag into a folder.
python3 rtest/tools/mklevel.py <dump folder> 1 <work>/lvl1.bin          # level 1 for the 32X (game data: stays local)
make -C rtest LEVEL=<work>/lvl1.bin GENDEV=<sh-elf toolchain>            # -> rtest/build/AvP_RT3.32x (512 KB: all in bank 0)
gcc -O2 -o hosttest rtest/host/hosttest.c rtest/src/render.c rtest/src/tables.c   # the same renderer on the PC
```

The toolchain: sh-elf GCC 12.1 (as BlakeStone32X's). Built here from gcc-mirror's `releases/gcc-12.1.0` with
Ubuntu's `binutils-sh4-linux-gnu` (`--isa=sh2`, `-EB`), no newlib (`src/libc.c`, `src/string.h`).

Pad: the d-pad takes the camera; START opens the pause menu (Metal Slug CD32X's: UP / DOWN pick, LEFT / RIGHT
change, A or START does it, B goes back): VIEW SIZE (320x224, 320x192, 288x176, 256x160, 224x144), FLOORS on/off,
FLOOR DETAIL full / half, CPUS 2 / 1 (a test: the second SH2 idle), CAMERA auto / d-pad, PLACE 1-4, CORE (the
dual-cart: Tzar's game, tools/build_duo.py). The settings are saved to bank 31 + 0x10000 (the SD card). RT1 had these on
A / B / C / START; START is the pause button (the owner, 2 Dec 2026). On screen: pictures a second, the frame's draw time,
the master's walls (W) and floors (F).

## Measured (RT1, the same renderer; ares, `ARES_32X_TIMING=console`, 2 Dec 2026; 56 s of the camera loop each)

| View | Floors | Pictures a second |
|---|---|---|
| 320 x 224 (full screen) | full detail | **21.4** average (19-31) |
| 320 x 224 | half detail | **27.7** average (20-31) |
| 256 x 160 | full or half | **30.6**: held at 30 (the next step is 60) |

Tzar's ROM on the same model: 12-13 (HIGH), 15 (LOW). Not yet on the console.

Where the time goes (the master's half, a corridor at full screen): walls ~15 ms, floors/ceilings ~26 ms. A wall
pixel costs ~16 cycles (texture in the cart, one frame-buffer write each); a floor+ceiling pixel pair ~36
instructions (`src/r_asm.s` R_SpanAsm: a cell lookup per pixel, since every cell has its own floor and ceiling).

## Made from

BlakeStone32X's speed test (MicroNut99/BlakeStone32X `src/`: main loop, the two-SH2 split, the wall column loop, the
floor span method) and its `mars/` - D32XR's 32X code (Vic's and Chilly Willy's: cart header, SH2 start, hardware
library). The 68000 program is the test's own since RT3 (`mars/src-md/rt_md.s`: pad, settings in bank 31, the core
switch; D32XR's m68k.bin is no longer used).
