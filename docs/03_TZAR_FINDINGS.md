# 03 - Findings in the AvP 32X ROM, and what was done about them

Source: the ROM only (`Alien vs Predator All.32x`, 17 MB, header `GM AVP32X-00`), not the source code.
Everything here was found by disassembling it and running it - in ares (with the console's timing) and on a
console with a Mega EverDrive PRO. The fixes were patches to the ROM; in source code each one is a few lines.
Where something is a property of the EverDrive rather than a mistake, it says so.

## Finding these places in the source code

The addresses below are where the code sits in the ROM (an SH2 address 0x020xxxxx is ROM offset 0xxxxxx; the
68000's 0xFFxxxx addresses are code the program copies into work RAM). A map file (`-Wl,-Map=...`) or
`sh-elf-objdump -d` on the .elf gives the function names at those addresses directly - as long as the source is
the one that built this ROM. Otherwise, search the source for:

| Bug | Search for |
|---|---|
| 1. black dots | `4200` (the palette: 0x20004200, or a name like `MARS_CRAM` / `palette`); every write to it outside the frame swap |
| 2. bank switching | `A130F` (0xA130F3-FF, the bank registers), in the 68000 code for command 8; on the SH2 side `0x0800` written to COMM0 |
| 3. the save | `A130F1` and `200001` (Sega's save RAM switch and address), in the 68000 code for commands 30 / 31 and at boot |
| 5. SH2 code in the cart | the copy of the SH2 code to SDRAM (`0x06000000` / `0x26000000`, 0x764 bytes) and the linker script's sections |

## The ROM's 68000 commands (the numbers used below)

"Command 8", "command 31" and so on are the AvP 32X ROM's own numbers - not the CD32X stack's ledger and not the
template's commands (docs/01). They are how the ROM's SH2 code asks its 68000 program for something:

- The SH2 writes the command number to the high byte of COMM0 (0x20004020; the 68000 sees it at 0xA15120), any
  argument in its low byte and in COMM2 (0x20004022), then waits for COMM0 to go back to 0.
- The 68000 program (7,020 bytes at ROM 0xF5A, copied to work RAM 0xFF8000 and run there) takes COMM0's high
  byte as an index into a table of 48 word offsets at 0xFF872A (ROM 0x1684), each relative to 0xFF872A, jumps
  there, and clears COMM0 when done.

All 48 commands: **[docs/04_AVP_68K_COMMANDS.md](04_AVP_68K_COMMANDS.md)**. The four in these findings:

| Command | What it does | 68000 entry (work RAM) | Sent by the SH2 at |
|---|---|---|---|
| 8 | bank switch: COMM0 = `0x0800` + window, COMM2 = bank | 0xFF8FAC | `set_bank` 0x02004FDC (called by `map_group` 0x0200D838) |
| 30 | read a save byte (from the save's copy in work RAM, 0xFF9C50, filled from Sega's save RAM at boot) | 0xFF8B8C | not traced |
| 31 | write a save byte: COMM2 = its offset, COMM8 = the byte | 0xFF8B2C | 0x0200DBB0 (writes the bytes that changed) |
| 47 | music: start / stop a `.ST` stream | 0xFF8C70 | `play_music` 0x0200E5C8 |

Commands 1, 2, 4, 23, 33-39 and 43 all go to the same entry, which does nothing. In the source code, the place to
start is wherever COMM0 is written: on the SH2 side the senders, on the 68000 side the table. The template
replaces these four with `cart_map()`, `save_read()` / `save_write()` and `mdp_play()` (README, sh2/cart.h).

## 1. Black dots and wrong colours in the pictures - a bug

**What happens.** The palette loaders and the fade write the 32X's palette (CRAM, 0x20004200) while the
picture is being drawn. The 32X keeps a palette write only while PEN = 1 (in a blank); Sega's 32X hardware
manual: "when PEN goes 1 -> 0, the written value is not guaranteed". Some entries are lost and keep the colour
of the picture before (often black). On the console, the docking-bay picture's colours 165, 166 and 175 came
out black on every pixel; pink came out salmon. Emulators don't model this, which is why it looks fine there.

**Where.** The picture loader (0x02005B8C), the level's loader (0x02006BCC), the start-up ramp (0x0200C814),
the start-up clear (0x02004E4C) and the fade (0x0200C000, which already kept a copy at 0x06025D18).

**The fix.** Every writer writes the fade's copy instead; the frame swaps (0x02004D0C, 0x02004E74, 0x02004EBC,
0x02004EF4) wait for the new frame - the start of the vertical blank - and then copy it into the palette,
reading each entry back until it holds (`archive/src/avp_pal.s`). The template does the same: `pal_set()`
writes a copy, `screen_flip()` commits it in the blank (`sh2/cart.c`).

**In the source code:** write the palette only in the vertical blank (right after the swap), or through a copy.

## 2. Bank switching does nothing on the EverDrive PRO - an EverDrive rule

**What happens.** The 68000's command 8 writes the SSF bank registers (0xA130F2-FE) with RV = 0. With the 32X
on, the EverDrive PRO takes a cart-register write only while RV = 1 (measured on the console, 25 Oct 2026;
krikzz's RTL agrees). The writes are ignored, so the wrong data is in the windows: garbage on the select screen
and the menu background, then a hang at the level load.

**The fix.** Command 8 sets RV = 1, writes the register, clears RV - from work RAM, since with RV = 1 the cart
leaves 0x880000 (`archive/src/avp_mdp.s` hook8). The template's `cart_map()` does it the same way.

## 3. The save never reaches the cart - with the 32X on

**What happens.** The save is read at boot (0xFF9900) and written by command 31 (0xFF8B52) through Sega's SRAM
mapping: 0xA130F1 = 1, then odd bytes at 0x200001. With RV = 0 the 68000 does not see the cart at 0x200000 at
all, so nothing is read or written.

**The fix.** The save goes to the EverDrive's bank 31 (its battery RAM, which it keeps on the SD card as
`MEGA/gamedata/<ROM name>/bram.srm` when the header declares save RAM): RV = 1, bank 31 in window 7 for the
moment, the W bit only around the write. A record mark and a 16-bit sum, so a blank card reads as "no save".
The save is loaded at the SH2's first read of it rather than at boot - see 5. Template: `save_read()` /
`save_write()`.

## 4. 17 MB does not fit - size, not a bug

The EverDrive PRO's cart is 16 MB, and of that the last 2 MB (page 7: banks 28-31) belong to the EverDrive
(bank 31 is the save). So a game has 14 MB, banks 0-27. The three music files (TITLE.ST, SELECT.ST, ENDING.ST,
3.5 MB) went off the cart: played by MD+ from the SD card as CD audio tracks made from the game's own .ST data,
so the music is the same. The rest repacked into 27 banks (the group table rewritten).

## 5. The SH2s run their code from the cart - a hazard

The SH2 program copies only 0x764 bytes to SDRAM; the rest runs from the cart. With the EverDrive, an SH2 that
reads the cart while the 68000 has RV = 1 gets garbage (console-measured) - and for code that is a crash.
Command 8 itself is safe enough because the master waits on it. But anything the 68000 does with RV = 1 while
the master runs free (the patches' own save load and MD+ check at boot, at first) can land on an instruction
fetch: in ares the boot then stopped at the title screen. That RV = 1 work was moved into commands the master
waits on. **In the source code:** keep RV = 1 windows inside commands the SH2s wait for, and keep the waiting
loop (and the other SH2) in SDRAM. The template's `cart_cmd()` is RAMCODE for that reason.

## 6. Speed - not a bug

12-13 pictures a second on DETAIL HIGH, 15 on LOW (ares with the console's timing). Even with every memory
access made free it reached only 15-16, so the time is the SH2s' own arithmetic in the renderer, not the cart.

## 7. Not found / not explained

- In a console video the level's first frame stood still for 25 s (0:55 to the end). It did not happen in ares;
  it may be a hang, or the recording may have just stopped there.
- MD+ needs 0x03F7F6-0x03FFFF of bank 0 free (its registers appear there while it is open). F234.PIC was there
  and was moved. Not a bug - only a rule for MD+ builds.

Nothing else in the game misbehaved in the test runs.

## How the fixes were made

It's all in `archive/`:

1. Black dots (`archive/src/avp_pal.s`): the places where the code writes the palette now write to a spare copy instead. At each frame swap, the new code waits for the blank between frames and copies the colours into the 32X's palette.
2. Bank switching (`archive/src/avp_mdp.s`): the bank-switch command now sets the control bit the EverDrive needs, changes the bank, and clears the bit again. That code runs from the 68000's work RAM.
3. Save (`avp_mdp.s`): the save read and write now use the EverDrive's save bank instead of Sega's standard save memory.
4. Size (`archive/tools/build_cd32x.py`): this script takes the 17 MB ROM, takes out the music, repacks the rest into 14 MB and applies all the patches. The music files are turned into CD audio tracks for MD+.
