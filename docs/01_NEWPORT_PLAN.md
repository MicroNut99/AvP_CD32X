# 01 - The new port: AvP CD32X from the Jaguar game's C source

**Decided 2 Dec 2026 (the owner):** the patched 32X ROM (Tzar's, the rest of the README) is set aside. Its two
problems cannot be patched away: the renderer runs at 12-15 pictures a second, and its palette code writes the
32X's palette outside the blank, which loses colours on the console (black pixels, wrong tints: the console capture
of P224 against the file's own pixels, 2 Dec). The new port is built the SuperTux CD32X way: the game's own program
recompiled for the 32X, everything around it - pictures, sound, data - done for the 32X.

## The reference

[Joshua-1248/Alien-V.S.-Predator-Atari-Jaguar-PC-Port](https://github.com/Joshua-1248/Alien-V.S.-Predator-Atari-Jaguar-PC-Port)
at `0be20a1` (RE #52 R502, 26 Nov 2026), fetched by `tools/fetch_avppc.sh` into `reference/` (ignored by git). It is
the authority on what the game does. Its licence file asserts no licence over the game-derived code, so none of it
is committed here; this repository holds our 32X side and the tools.

What it is (read 2 Dec 2026):
- **`src/game/`: the Jaguar's 68000 program as readable C** - 24 files, 7,220 lines: player, AMP (the creatures),
  doors, levels, HUD, the front end (MJP), music control, EEPROM save. Compiled for x86 it is 240 KB of code and
  253 KB of zeroed data, of which `amp.c` alone has 239 KB (its maps and tables - to be measured and fitted).
  70 files are a checked reference; the PC's changes are 570 recorded edits applied into a generated tree.
- **`AvpRuntimeOps` (`include/avp_runtime.h`)**: the seam. Drawing the maze, sprites, HUD and text, sound and
  music, file loading, vblank, collision queries go through it. A 32X back end implements these; the game C stays.
- **The Jaguar's GPU/DSP work is not in the C**: the PC port re-implements the maze drawing (a column raycaster,
  `new/jaguar/avp_gpu/maze2_*`, `software_renderer.c`), the JPEG pictures, the FullSynth sound. These are the parts
  the 32X version writes itself.
- **The game runs its simulation at 10 Hz** (the PC port says so throughout `pc_main.c`); drawing is separate.
- **The data comes from the user's `AVP.jag`** (4 MiB, SHA-256 `b31ca5c2...`): FILES.DAT, 240 records, GZIP / JPEG
  compressed, found at 0x2F8178; 15 mazes of 64 x 64.

Checked here: it builds (GCC, `avp_pc`, 2.7 MB) and runs headless under Xvfb with the owner's `AVP.jag`: title menu,
and with `debug_mode_immediate_in_game = 1` the first Marine level.

The other source the owner pointed at, videogamepreservation/avp `AvP_vc`, is Rebellion's 1999 **PC** game (full
polygon 3D, a different game): not a base for the 32X.

## The plan (estimates until a milestone measures them - rule 5)

| | What | Done when |
|---|---|---|
| **M0** | Measure on the PC build: the game's RAM per level (maps, AMP, doors, objects), the C's time per 10 Hz tick, the view's size and what one picture costs (columns, sprites, HUD), the data's size unpacked | numbers in docs/02 |
| **M1** | A host build shaped like the 32X: the game C + our own back end in plain C with the 32X's limits (memory budget, 8-bit palette picture, fixed point, data as it will sit in the cart). The game's state matches the PC port tick for tick (a checksum per tick, as Metal Slug's docs/03) | same state 10 minutes of recorded input |
| **M2** | The 32X build: the game C on the master SH2, the picture on both SH2s, the 68000 for the pads and the cart; data converted into the EverDrive's cart (pages 0-6); ares, then the console | a level playable on the console |
| **M3** | Sound and saves: effects on the PWM, music (the title, the ending) as MD+ tracks rendered from the FullSynth, the EEPROM save in bank 31 | both on the console |
| **M4** | Speed and polish | - |

Ground rules as before: no game data in any repository (the converted cart and the tracks stay on the owner's disk),
the boot stack untouched, page 7 never used, ares for every run and the console decides, palette writes only in
the blank.
