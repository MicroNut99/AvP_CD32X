# AvP 32XCD

Research into running **Alien vs Predator 32X** (the homebrew 32X port of the Atari Jaguar game: header
`TZAR 2026.NOV`, `GM AVP32X-00`) as a **CD32X** game on the stack of
[MicroNut99/CD32X-BootCamp](https://github.com/MicroNut99/CD32X-BootCamp): the program and its data from a disc,
the cart RAM of the Mega EverDrive PRO as the 32X's ROM.

Started 1 Dec 2026. Everything below was measured on the one ROM this repository knows (17,825,792 bytes). Where
something is a reading and not yet a measurement, it says so.

## Rules

1. **No game data in this repository, ever:** no ROM, no disc, no extracted files, no decoded pictures or sounds, no
   text from the game. `.gitignore` keeps `rom/`, `extracted/`, `build/`, `work/`, `*.32x`, `*.bin`, `*.png` out. The
   extracted files live on the owner's disk (`S:\KoboPort\sega-toolchain-12.1\sega\AvP_32XCD\extracted\`).
2. **The boot stack is off limits** unless the owner asks for a change by name (BootCamp rule 4).
3. **The EverDrive's page 7 is never used** (banks 28-31; bank 31 is its battery RAM).
4. **ares (MicroNut99/ares_android) for every emulator run; the console decides.**
5. **Measure before building on an estimate.**

## Tools

```
python3 tools/avp_extract.py <rom.32x> extracted     # every file, the start-up code, manifest.txt
python3 tools/pic2png.py extracted/files/*.PIC       # the pictures, to look at (never commit the .png)
```

## How the ROM is put together

**The header.** `SEGA SSF` at 0x100: the EverDrive's SSF mapper, 512 KB banks. 34 banks (17 MB). Save RAM
0x200001-0x203FFF. Pads `J6`.

**The 32X start.** The header at 0x3C0 is Sega's "SAMPLE PROGRAM" one: 0x764 bytes from ROM 0x57894 to SDRAM
0x06000000; master entry 0x06000240, slave 0x06000244, VBRs 0x06000000 / 0x06000120 (the same four addresses as the
CD32X stack's games). That code only starts things: the master calls ROM 0x57880, then its main loop at ROM 0xC7E8;
the slave jumps to ROM 0x5118. **The SH2 program runs from the cart**, ~0x800-0x5B000 of bank 0 (code, tables, the
file directory); the rest of bank 0 is empty.

**The 68000.** 7,020 bytes from ROM 0xF5A copied to work RAM 0xFF8000 and run there - the SH2s have the cart to
themselves. It touches the comm registers (0xA15120-0xA1512C), the 68S FIFO (0xA15130 / 0xA15132 / 0xA15138), the VDP,
the pads, 0xA130F1 (save RAM) and the Z80 bus request once. **It never writes the YM2612: all sound is the SH2s' PWM.**

**The file system.** Two tables in bank 0:

- 0x2B060: 19 *groups*, 4 bytes each - first bank, bank count, window slot. A group is a set of banks switched in
  together at one window of the cart (0x080000-0x3FFFFF).
- 0x2B0B0: 153 *files*, 24 bytes each - name, group (255: bank 0, always there), address as the SH2 sees it
  (0x02000000 + window offset), size. ROM offset = bank x 0x80000 + (window offset - slot x 0x80000).

| Group | Banks | Window | Holds |
|---|---|---|---|
| 0 | 1-2 | 0x200000 | the sprites S00-S62.S32 (always needed) |
| 1-7 | 3-16, two each | 0x100000 | the levels: L1, L2, L3, L4, L5-L7, L8-L13, L14-L15 (.L32, magic `AV32`) |
| 8-10 | 17, 18, 19 | 0x080000 | one per character: HUD0-2, OVL0-2, TRK, COCOON |
| 11 | 20-21 | 0x300000 | SFX.RS, the sound bank (809 KB) |
| 12-14 | 22-24, 25, 26-28 | 0x200000 | TITLE.ST, SELECT.ST, ENDING.ST (streams, 1.3-1.4 MB) |
| 15-17 | 29, 30-31, 32 | 0x080000 / 0x100000 / 0x380000 | the pictures P205-P237.PIC, CREDITS.BIN |
| 18 | 33 | 0x200000 | the computer terminals CP104-CP132, COMP, COMPBG |
| 255 | 0 | fixed | MSGFONT, PAUSE, SFXF.RS, SFX32.IDX, FRONT.PAL/.INV, F234/F235.PIC, RDB, CRY (the Jaguar's CRY table) |

Formats known so far: **.PIC** = u16 width, u16 height, 256 x 32X palette, 8-bit pixels (checked whole on two).
**.L32** = `AV32`, the level number, then pointers already relocated to the group's window (0x0210xxxx) - a level
only works where its group puts it. A string in the program ("level %d: %d walls, %d flats") says the renderer is
still the Jaguar game's walls-and-flats engine. **.ST**, **.RS**, **.S32**: not decoded yet.

**How full the banks are** (the last byte that is not fill): bank 0 68 %; the last bank of each level group 20-91 %
(banks 4, 6, 8, 10, 12, 14, 16: 32, 48, 44, 52, 91, 76, 20 %); groups 8-10 28-35 %; bank 25 12 %; banks 28-33
67-100 %. 12,921,176 bytes of files + ~360 KB of program in 17 MB.

## CD32X compatibility: what this means

1. **Too big for the CD32X cart layout as it is.** The stack's 16 MB layout uses pages 0-6 only (banks 0-27, 14 MB).
   This ROM puts groups 14-18 - ENDING.ST, the pictures, CREDITS, the computer terminals - in banks 26-33, and bank 31
   (the EverDrive's battery RAM) holds half of group 16. Moved as it is, it would not run.
2. **But it only needs one group of each kind at a time.** The groups are already what a CD32X game wants: a level,
   a character, a stream - each loaded when it is needed. On a disc they would be files, loaded into one fixed set of
   cart pages when the game switches the group in, as Metal Slug CD32X loads its mission pages. What has to stay
   resident: bank 0 (program, directory), group 0 (sprites), group 11 (sounds) - ~2.4 MB. The largest group to swap
   in is a level (two banks, 1 MB) or a stream (three banks, 1.5 MB).
3. **The program already sits where the stack expects it.** The SH2 entries and VBRs are the CD32X stack's own
   addresses. Whether the SDRAM the program uses leaves the stack's room is not checked yet.
4. **The 68000 runs from 0xFF8000-0xFF9B6C.** The Mega CD BIOS keeps work RAM of its own (BootCamp Evolution4: the
   top of work RAM); whether the two meet is the first thing to check.
5. **The bank switch.** On the cart it is the SSF mapper's registers, written by the 68000. Under the CD32X stack the
   group switch becomes a load from the disc; where the game does its switch, and how its window offsets map onto the
   stack's pages, is not found yet.
6. **No music.** The game is PWM only. A CD32X disc can add CD audio tracks.
7. **Saves** go to the cart's save RAM (0x200001); on CD32X that needs a home (the Mega CD's backup RAM, or the
   EverDrive's, outside page 7).

## Next

1. Find the group switch in the 68000 program and in the SH2 code (who asks, how, where the 68000 writes the SSF
   registers).
2. The SH2 program's SDRAM and the 68000's work RAM against the stack's maps (BootCamp docs/04).
3. Run the ROM in ares as it is, as the reference for everything that follows.
4. A first CD32X build: bank 0, group 0 and group 11 resident, one level group loaded from the disc.
