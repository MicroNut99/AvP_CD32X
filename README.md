# AvP CD32X

> **New direction (2 Dec 2026): a new port from the Jaguar game's C source** - see
> [docs/01_NEWPORT_PLAN.md](docs/01_NEWPORT_PLAN.md). Everything below is the earlier work on the patched 32X ROM,
> kept as the record: on the console it is slow (12-15 pictures a second) and its palette code loses colours.
>
> **The dual-core cart (2 Dec 2026, AvP_DUO v1):** one 14 MB ROM for the EverDrive PRO with the render test (rtest,
> bank 0) and Tzar's AvP 32X (its MD+ build, banks 1-27); the test's pause menu has `CORE` to start Tzar's game.
> Tzar's core now has the palette fix (the black dots, `src/avp_pal.s`); both save to the SD card (bank 31: Tzar at
> 0, the test's settings at 0x10000). See "The dual-core cart" below.

Research into running **Alien vs Predator 32X** (the homebrew 32X port of the Atari Jaguar game: header
`TZAR 2026.NOV`, `GM AVP32X-00`) as a **CD32X** game on the stack of
[MicroNut99/CD32X-BootCamp](https://github.com/MicroNut99/CD32X-BootCamp): the program and its data from a disc,
the cart RAM of the Mega EverDrive PRO as the 32X's ROM.

Started 1 Dec 2026. Everything below was measured on the one ROM this repository knows (17,825,792 bytes). Where
something is a reading and not yet a measurement, it says so.

**Where it stands (2 Dec 2026):** two builds from one tool. **v2** (`AvP_CD32X`): music as CD audio from the Sega
CD, the save in its backup RAM - runs in ares, console not yet run. **MD+** (`AvP_MDP`, `--mdp`): no Sega CD - the
same music from the EverDrive's SD card through MD+, the save in the EverDrive's bank 31 (`.srm`) - runs in ares
(music commands, save written and read back), console not yet run. The levels have no music in either, as in the Jaguar game.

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
6. **The music is PCM in the cart** (the `.ST` files, below), played through the PWM; it can become CD audio tracks.
7. **Saves** go to the cart's save RAM (0x200001); on CD32X that needs a home (the Mega CD's backup RAM, or the
   EverDrive's, outside page 7).

## Found 1 Dec 2026 (second pass): the bank switch, and where the audio is

**The bank switch, end to end.**
- SH2 `map_group(group)` at **0x0200D838**: reads the group's row at 0x0202B060, compares each slot with a shadow in
  SDRAM (0x06025F64: the group last mapped there + 1), and for each slot that changes calls `set_bank(slot, bank)`
  at **0x02004FDC**. Called from two places (0x0200D8E6, 0x0200D9D8). If anything changed it ends at 0x0200500C:
  the slave is told through COMM4 to purge its cache, and the master purges its own.
- `set_bank` sends the 68000 **command 8**: COMM0 = `0x0800 | slot`, COMM2 = bank; it waits for COMM0 = 0 before
  and after, in a loop that runs from the cart (cached after its first pass).
- The 68000's command table (COMM0's high byte, 48 entries at 0xFF872A in work RAM): command 8 writes COMM2's bank
  to `0xA130F1 + 2 x slot`, the SSF bank register, and clears COMM0. Commands 1, 2, 4, 23, 33-39 and 43 go to the
  same do-nothing entry.

So **one SH2 routine and one 68000 command** decide which data the game sees; every group change passes through
them. That is the place to add a CD load or a CD audio track.

**The audio.**
- **The `.ST` files are the music, as 8-bit unsigned PCM:** header `ST`, the sample count, a loop point, 0; then
  the samples (a smooth wave around 0x80, mean step 2.7 between samples). TITLE.ST 1,305,330 samples, loop at
  674,518; SELECT.ST 43,538 (loop 32,647); ENDING.ST 1,350,450. Sample rate not measured yet. **Together 7 banks
  (3.5 MB): groups 12, 13, 14.**
- **SFX.RS is the sound effects:** 96 sounds, 769,589 bytes, the longest 38,230 bytes, some with loop points (`RS`,
  the count, then offset / length / loop per sound). SFXF.RS: 3 more. They are mixed live by the SH2s, several at
  once. CD audio plays one track at a time, after a seek, so the effects stay where they are.

**What that does to the size.** With the three `.ST` groups as CD audio tracks the game needs **27 banks**: bank 0,
the sprites (2), the sounds (2), the levels (14), the characters (3), the pictures (4), the terminals (1). The CD32X
layout's pages 0-6 are 28 banks. **It fits with one bank to spare**, nothing loaded from the disc during play, and
the disc carries the music: the game's own (from the `.ST` files) and the owner's new tracks.

## The CD32X build (v1, 1-2 Dec 2026)

```
python3 tools/build_cd32x.py <Alien_vs_Predator_All.32x> <out_dir> [--level G:music.wav ...]
```

Needs `m68k-linux-gnu-as/ld/objcopy` (Debian `binutils-m68k-linux-gnu`), `genisoimage`, Python with numpy. Out:
`AvP_CD32X.32X` (14 MB, for the Mega EverDrive PRO), `AvP_CD32X.cue` / `.bin` (the disc, to burn). Everything it
writes is game data: it stays on your own disk.

**The cart** - 28 banks, pages 0-6, page 7 untouched:

| Bank | Holds |
|---|---|
| 0 | the program, as it was, plus `src/avp_md.s` at 0x060000 |
| 1-2 | sprites (group 0) |
| 3-16 | the levels (groups 1-7) |
| 17-19 | the characters (groups 8-10) |
| 20-21 | the sounds (group 11) |
| 22-25 | the pictures (groups 15-17) |
| 26 | the computer terminals (group 18) |
| 27 | free |

Groups 12-14 (the `.ST` music) have no banks any more: their rows say "0 banks", so the game's `map_group` maps
nothing for them. Every other file reads back byte for byte the same through the new group table (checked).

**The changes to the game's code** (each checks the bytes it replaces before it writes):

| Where | Was | Now |
|---|---|---|
| cart 0x82A (68000 reset) | `moveq #0,d0 / move.w #0x3FFF,d1` | `jmp cd_boot`: the Sega CD's Sub-CPU started from the cartridge, as the BootCamp's `edboot/edcd_md.s` does (its BIOS unpacked from the Sega CD's ROM into PRG-RAM, `src/avp_sub.s` at 0x6000), then back |
| 0xFF8FAC (68000 command 8, the bank switch) | the bank written to `0xA130F1 + 2 x slot`, a byte, RV = 0 | the same bank as a word to `0xA130F0 + 2 x slot` **with RV = 1** (`hook8` works out the address) |
| 0xFF8C70 (68000 command 47, music) | start the `.ST` stream at cart 0x200000 / stop it | `hook47`: the music's group comes in COMM2; a CD track is played instead, the stream never starts; "stop" stops the CD too |
| 0xFF9740 (the main loop's once-a-frame work) | `tst.w 0xFFFFC768` | `jsr hook_vb`: the Sub-CPU's level 2 interrupt (its BIOS counts on one a frame), then the same `tst` |
| SH2 0x0200E5C8 (`play_music`) | `mov #22,r5` (the stream's volume) | `mov r8,r5`: command 47 carries the music's group (12 / 13 / 14) |

**Why command 8 had to change: the ROM as it is cannot switch banks on a Sega 32X with the EverDrive PRO.** With the
32X on, the cart takes register writes only while RV = 1 (CD32X-BootCamp docs/12, measured on the console 25 Oct
2026; ares models it). The game writes its bank registers with RV = 0, so in ares the original ROM never switches
a bank: the intro pictures and the menu come out as noise, the levels cannot load. The write is now made from the
game's own work-RAM code with RV = 1, as the BootCamp's launcher writes the same registers. During those few
microseconds an SH2 reading the cart on the EverDrive gets garbage, not a wait (`edsave3`); the switches happen at
loads, when the master waits on COMM0 in a cached loop.

**The music.** The Sub-CPU program (`src/avp_sub.s`) takes "play track n repeating / once / stop" from the 68000
(COMCMD0 + the main flag) and makes the BIOS calls the stack makes (DRVINIT and the track list, CDCSTOP, MSCSTOP,
FDRSET, MSCPLAYR / MSCPLAY1). The disc:

| Track | What | From |
|---|---|---|
| 1 | data: `README.TXT` only | - |
| 2 | title (the menu and the briefings), repeating | TITLE.ST: the whole stream, then its loop part twice more (4:45) |
| 3 | character select, repeating | SELECT.ST: its start, then its 1.2 s loop to 3:06 |
| 4 | ending, once | ENDING.ST (2:30) |
| 5 ... | a level group's music, repeating (`--level G:file.wav`, in that order) | the owner's |

The `.ST` sample rate is 9,003 Hz: the 68000's mixer runs once per two PWM samples (each mixed value is written to
the PWM twice) at 23,011,360 / (1279 - 1) = 18,006 Hz, and its 240 Hz tick counts 37.51 passes - 9,003 / 240.

**ares (the owner's `ares_android`, `neo68k-model` branch, `--machine cd32x --ramcart-type everdrive
--ramcart-boot AvP_CD32X.32X`, US BIOS), 2 Dec 2026:**
- the intro (Tzar, the USCM logo, the transmission with its pictures), the menu with its picture, character select
  (Alien), the briefing, the training level: all drawn, the level running at 15-16 pictures a second;
- the sound recorded and compared with the `.ST` data: the title music from ~5 s (correlation 0.99), the select
  music on the select screen (0.91), the title again for the briefing, nothing from the CD once the level loads;
  the level's effects through the PWM as before.

## v2 (2 Dec 2026): saves in the Sega CD's backup RAM; the speed measured

**Level music:** none, and none wanted - in the Jaguar game the levels have only their effects (the owner). The
`--level` option is gone.

**Saves.** The game keeps its whole save - the three "restore game" slots and the settings, 2,576 bytes - in work
RAM at 0xFF9C50. It read it at boot from Sega's SRAM and wrote it a byte at a time with 68000 command 31 (the SH2's
`0x0200DBB0` writes the 160 bytes it uses, only those that changed). Both with RV = 0: neither ever worked with the
32X on. Now:
- boot (0xFF9900 patched, `cd_load`): the Sub-CPU reads the file `AVP32X_SAVE` from the Sega CD's backup RAM
  before it starts the drive and hands it over in 12-byte chunks through the command registers (`0x04nn`);
  no file: the buffer stays as the reset cleared it ("NO GAME" three times);
- command 31 (0xFF8B52 patched, `cd_dirty`): the game's own code has put the byte in the buffer; the write is
  marked, and a second after the last one `hook_vb` sends the buffer, one chunk a frame (`0x05nn`, ~3.6 s), then
  `0x0600`: the Sub-CPU writes the file (BIOS BRMWRITE, 41 blocks of the 125 free in the console's 8 KB).
One file holds all three slots. ares: boot with no file - "NO GAME" x3; a test build (`AVP_TESTSAVE=1`) that writes a
pattern when there is no file and writes back what it loaded: first boot the file is written (the pattern found in
the backup RAM image), second boot it is read and written back unchanged - the load and the save both work. The game
writing its save from a level was not reached in ares.

**Why the game is slow - measured** (ares, the first training level, the Alien, `--stats`):

| Timing | DETAIL HIGH | DETAIL LOW |
|---|---|---|
| console (`ARES_32X_TIMING=console`, calibrated against the console) | 12-13 pictures a second | 15 |
| console, but the SH2s' cart reads free | 15-16 | - |
| ares's own (no bus costs) | 15-16 | - |

- It is the port's own renderer on the two SH2s, the same code as the cart ROM: nothing in v1 / v2 runs per frame
  (the bank switch runs at loads, the music is on the Sega CD, the save at most once after a write).
- Even with every memory access free it stays at 15-16: most of the time is the SH2s' arithmetic.
- Cart reads cost the rest (12-13 -> 15-16): the SH2 program runs straight from the cart (only 0x764 bytes are put
  in SDRAM), and every cache miss is a cart read. Moving the hot SH2 code into the 32X's SDRAM is the one speed-up
  open from outside the renderer: at best ~20-25 %.
- The game's own options help: DETAIL LOW gave 15 on console timing.

**Open:** the console (not run yet); the speed-up above.

## The MD+ build (2 Dec 2026, in progress): no Sega CD

The disc holds nothing but the music (track 1 is a README), so the same tracks can come from the EverDrive PRO's
SD card through MD+ (krikzz `mdp.sv`; BootCamp docs/14, ledger section 40) and the Sega CD is not needed at all.

```
python3 tools/build_cd32x.py <Alien_vs_Predator_All.32x> <out_dir> --mdp      # -> AvP_MDP.32X / .cue / .bin
```

On the SD card: `AvP_MDP.32X`, `AvP_MDP.cue`, `AvP_MDP.bin` in one folder (one name: the cue beside the .32X is what
turns MD+ on). Start `AvP_MDP.32X`. The Sega CD build (v2, `AvP_CD32X`) stays as it is.

What is different (`src/avp_mdp.s` in place of `avp_md.s`; the cart, its banks and the disc image are the same):
- **No Sega CD start and nothing written to 0xA12xxx** - the reset and once-a-frame patches are left out. A write
  to 0xA12000 puts MD+ in its Mega-CD mode (Mega Man X CD32X docs/15).
- **Music:** command 47 (with the SH2's `play_music` patched as in v2) sends MD+ `0x12tt` (title track 2, select 3,
  repeating) / `0x11tt` (ending 4, once) / `0x1300` (stop). MD+ is probed once at boot ("RATE" at 0x03F7F6 / F8);
  without it the game runs silent where the music was. Each command waits while 0x03F7FE is not 0, as the
  console-proven `mdplus/merge_nocd.py` does.
- **MD+'s registers sit at 0x03F7F6-0x03FFFF of window 0.** The only file there, `F234.PIC` (0x03EAE0-0x0464E4),
  moves to bank 0's free 0x058000; only its directory entry names it (checked: no other reference in the ROM).
- **Saves in bank 31**, the EverDrive's battery RAM, which the OS keeps on the SD card as
  `MEGA/gamedata/AvP_MDP.32X/bram.srm`. The header's `RA` entry is set to the BootCamp's `EDCD_SAVE=1` one
  (0x200001-0x23FFFF, 256 KB kept, console 25 Oct 2026). Layout: `AVPS` at 0, a 16-bit sum of the save's bytes at 4,
  the game's 2,576 bytes from 0x10. Command 31 (the game's only save writer, with the SH2 waiting for each byte)
  writes the byte and the new sum straight into the bank; the boot reads it back if `AVPS` and the sum are right,
  and otherwise starts the bank at zeros, as the buffer.
- Every access with RV = 1 runs from work RAM (copied to 0xFFF840 at boot); bank 31 borrows window 7 for the moment
  and its bank is put back (the slot-7 bank is kept by the command-8 hook). The W bit is on only around the writes.

**Why the save is read at the SH2's first save-byte read, not at boot.** With the EverDrive, an SH2's cart read while
RV = 1 returns garbage (console, 26 Oct 2026; ares models it), and AvP's SH2s run their code straight from the cart.
The first build read bank 31 at boot (0xFF9900), where the master SH2 runs free: in ares it fetched garbage
(illegal instructions at 0x0200C24A) and stopped at "Porting by Tzar". Now RV = 1 happens only inside commands the
master is waiting on, as the game's own command 8: command 30 (0xFF8B8C patched, `cd_first`) loads the save the
first time; command 31 writes. ares (`ARES_RV_LOG=1`): no SH2 cart read during RV = 1 in the whole run.

**ares, 2 Dec 2026** (ares_android `main`, `--machine 32x --ramcart-type everdrive`, the `.cue` beside the `.32X`; a
test copy with the `RA` entry blanked so ares uses its EverDrive model):
- MD+ opened, "RATE" read; at the title `[MD+] command 1202` - track 2, repeating. Intro, menu, briefing as v2.
- First boot (blank bank 31): `AVPS`, the sum, and the bytes the game writes; sum checks (0x849F).
- Second boot: the save read back; a marker byte put into bank 31 (sum fixed) was still there after the boot - read,
  not re-made.
- Not reached in ares: a save from a level. Not run on the console.

Delivered: `S:\KoboPort\sega-toolchain-12.1\sega\AvP_32XCD\build\AvP_MDP_v1\` - `AvP_MDP.32X` (md5 e141d352...),
`AvP_MDP.cue`, `AvP_MDP.bin` (the v2 disc's image: the same tracks; only track 1's README text differs).

## The dual-core cart (AvP_DUO)

```
python3 tools/build_cd32x.py <Alien_vs_Predator_All.32x> <work> --mdp --base 1 --name AvP_T
make -C rtest LEVEL=<work>/lvl1.bin
python3 tools/build_duo.py rtest/build/AvP_RT3.32x <work>/AvP_T.32X <work>/AvP_T.cue <out>     # -> AvP_DUO.32X / .cue / .bin
```

- **Bank 0: the render test** (rtest RT3), its own 68000 program now (`rtest/mars/src-md/rt_md.s`, in place of
  D32XR's m68k.bin): the pad into COMM8, the settings to and from bank 31, the core switch. Its header is the cart's:
  `SEGA SSF`, 14 MB, save RAM 0x200001-0x23FFFF (the whole of bank 31 kept on the SD card).
- **Banks 1-27: Tzar's MD+ build, moved up one bank** (`--base 1`: its group table names banks 2-27; its 68000
  module keeps window 0 at bank 1 in every CTRL0 write and starts its slot-7 shadow at bank 8).
- **The switch** (menu `CORE < TZAR AVP 32X >`, A): the test saves its settings, the 68000 maps window 0 = bank 1
  and windows 1-7 = banks 2-8 (RV = 1), clears the 32X's ADEN and RES (the SH2s held) and starts Tzar's ROM from its
  own reset vector - a cold start, so the SH2 boot ROMs load his SH2 program. Back: power off and on (or the
  EverDrive's menu). **Console unknown:** Sega's manual says ADEN and RES are set by the start code and "change
  not allowed"; ares takes the writes (`m32x/io-external.cpp`). If the console ignores them, the switch hangs on a
  black screen, and the fallback is the SH2s loading his program themselves (not built).
- **Saves, both on the SD card** (`MEGA/gamedata/AvP_DUO.32X/bram.srm`): Tzar's at bank 31 + 0 (`AVPS`, its sum,
  2,576 bytes: avp_mdp.s), the test's settings at bank 31 + 0x10000 (`AVPR`, 4 bytes, a check: rt_md.s).
- **The palette fix in Tzar's core** (`src/avp_pal.s`, in every `--mdp` build): every palette writer (the picture
  loader, the level's, the start-up ramp and clear, the fade) writes the copy the fade already keeps at 0x6025D18;
  the frame swaps (0x2004D0C, 0x2004E74, 0x2004EBC, 0x2004EF4) wait for the new frame - the start of the vertical
  blank - and copy it into the palette, each entry read back until it holds. (0x2004DB4 branches into the middle of
  the first swap, to 0x2004D5E: the hook is there, with r1, not at 0x2004D5A.) ares does not model the lost writes
  (PEN), so it shows the same pictures before and after; the console decides.
- **MD+ asked at the first music**, not at boot: at boot the master SH2 runs free from the cart and ares saw one of
  its reads land inside the probe's RV = 1 (`ARES_RV_LOG=1`). With the probe at the first command 47 (the master
  waits on it), no SH2 cart read during RV = 1 in the run.

ares, 2 Dec 2026 (ares_android `main`, `--machine 32x --ramcart-type everdrive`, a copy with the RA entry blanked so
ares uses its EverDrive model): the test runs, its menu, the settings saved (`AVPR`) and read back at the next boot
(the view size kept); CORE -> Tzar's boot screen, title (`[MD+] command 1202`), menu, intro; his save `AVPS` in bank
31 with its sum. Not on the console yet.

Delivered: `S:\KoboPort\sega-toolchain-12.1\sega\AvP_32XCD\build\AvP_DUO_v1\` (`AvP_DUO.32X` md5 1be92299...,
`.cue`, `.bin` = the v2 disc image) and `...\build\AvP_MDP_v2\` (Tzar's MD+ build alone with the palette fix and
the late MD+ probe: `AvP_MDP_v2.32X` md5 30018971...).

## Next

1. AvP_MDP on the console: music from the SD card, a save that survives a power cycle, `bram.srm` with a fresh
   date, no hang at a save.
2. The console run of v2 (Sega CD music, the backup-RAM save).
3. Speed: the hot SH2 code into SDRAM (at best ~20-25 %, see above).
