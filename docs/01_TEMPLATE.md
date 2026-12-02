# 01 - How the template works

## The cart (tools/mkrom.py)

14 MB = 28 banks of 512 KB, banks 0-27 (the EverDrive PRO's pages 0-6). The header says `SEGA SSF`: the
EverDrive's mapper puts a bank in each of 8 windows, and starts with bank n in window n.

| Bank | What |
|---|---|
| 0 | the program (crt0, the 68000 program at 0x800, the SH2 code after it). Must end before 0x03F7F6 |
| 0: 0x03F7F6-0x03FFFF | kept free: MD+'s registers appear there while it is open |
| 1-27 | the game's data (`data.txt`) |
| 28-30 | the EverDrive's - never used |
| 31 | the save: the EverDrive's battery RAM, kept on the SD card as `MEGA/gamedata/<ROM name>/bram.srm` |

The header also declares save RAM (0x200001-0x23FFFF, `RA` at 0x1B0): that is what makes the EverDrive keep
bank 31 on the SD card.

The SH2s see window n at 0x02000000 + n x 0x80000 (`CART_WINDOW(n)`); window 0 always holds bank 0.

## The commands (md/md_main.s <-> sh2/cart.c)

The SH2 writes the arguments to COMM10 / COMM12, then the command to COMM14, and waits (from SDRAM) until the
68000 puts COMM14 back to 0. Answers come back in COMM10 / COMM12.

| COMM14 | Name | In | Out |
|---|---|---|---|
| 0x424B 'BK' | bank | COMM10 bank 0-27, COMM12 window 1-7 | |
| 0x4D50 'MP' | MD+ play | COMM10 track, COMM12 1 repeat / 0 once | COMM10 1 sent, 0 no MD+ |
| 0x4D53 'MS' | MD+ stop | | COMM10 as above |
| 0x5352 'SR' | save read | COMM10 offset (even, 0-0xFFFE) | COMM12 the word |
| 0x5357 'SW' | save write | COMM10 offset, COMM12 the word | |

Also: COMM8 = pad 1, written every vertical blank. COMM0 answers D32XR's start-up probes (Mars_Init).

## Work RAM (68000)

| Address | What |
|---|---|
| 0xFF7F00 | the banks in windows 0-7 (words), then the MD+ state |
| 0xFF8000 | the RV = 1 routines (copied there at start) |
| 0xFFFE00 down | the stack |

## The save

`save_write(offset, buf, len)` writes a record: 'SAVE', the length, a 16-bit sum, the data. The mark goes on last,
so a write cut short reads back as no save. `save_read()` returns 0 for a blank card or a bad record. Records
anywhere in bank 31's first 64 KB; the menu's settings use 0xF000 (`SAVE_SETTINGS`), games 0x0000 on.

## The palette

`pal_set()` writes a copy; `screen_flip()` waits for the new frame (the start of the vertical blank) and copies it
into the 32X's palette, reading each entry back until it holds.

## The menu

`menu_run(title, items, n)`: RESUME, then the items. An item is a label, a value with names (LEFT/RIGHT change it),
a help line, an action (A/START). B leaves. It returns 1 if a value changed, so the game can save its settings.
The bottom line reads "MENU BY MICRONUT99".
