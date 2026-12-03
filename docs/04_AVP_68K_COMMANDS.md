# 04 - The AvP 32X ROM's 68000 commands: the whole list

All 48 entries of the command table in the AvP 32X ROM's 68000 program, read from its disassembly
(`m68k-linux-gnu-objdump`; the program is 7,020 bytes at ROM 0xF5A, copied to work RAM 0xFF8000 and run there).
How a command is sent: docs/03_TZAR_FINDINGS.md, "The ROM's 68000 commands". In short:

- the SH2 writes COMM0 (0x20004020) = command x 0x100 + a low byte, and COMM2 / COMM8 / COMM10 as the command
  needs, then waits for COMM0 to go back to 0;
- the 68000's dispatcher (0xFF8702) takes COMM0's high byte (above 47: ignored), looks up a word offset in the
  table at 0xFF872A (ROM 0x1684) and jumps to 0xFF872A + offset.

COMM0 / 2 / 8 / 10 are 0xA15120 / 22 / 28 / 2A for the 68000 and 0x20004020 / 22 / 28 / 2A for the SH2s.
"The VDP pointer" is a word at 0xFF9C22 that commands 5, 6, 7, 9, 20 and 27 use and advance. Only commands 8, 30,
31 and 47 were traced end to end and run (docs/03); the rest are described from their code alone, and
"probably" marks a reading of what the code is for.

| Cmd | Entry | What it does |
|---|---|---|
| 0 | 0xFF87CA | nothing, and COMM0 is not cleared (0 = no command) |
| 1, 2, 4 | 0xFF87C2 | nothing: COMM0 cleared |
| 3 | 0xFF8C3C | pad: COMM8 = pad 1 or 2 (COMM0's low bit), held buttons OR the presses latched since the last read; the latch is cleared |
| 5 | 0xFF8C24 | the VDP pointer = COMM2 |
| 6 | 0xFF8BEC | VRAM: COMM2 written at 0xC000 + (the pointer & 0x3FFF); the pointer + 2 |
| 7 | 0xFF9008 | VRAM: COMM2 written at the pointer (all 16 bits); the pointer + 2 |
| 8 | 0xFF8FAC | **bank switch**: the byte COMM2 to the SSF register 0xA130F1 + 2 x (COMM0's low byte & 7) |
| 9 | 0xFF8FD2 | CRAM (the Genesis palette): COMM2 written at the pointer & 0x7F; the pointer + 2 |
| 10 | 0xFF8E56 | a VDP register: COMM2 written to 0xC00004 |
| 11 | 0xFF8E20 | COMM2 into a table at 0xFFC7F4 [the pointer] (1,792 words at most); the pointer + 1 |
| 12 | 0xFF8DAE | sets up what command 13 uses: two sizes from COMM2's bytes (0xFFC7F0 / F2), clears a 64-word table at 0xFFC770 to 0xFFFF; probably a Genesis plane's scroll |
| 13 | 0xFF8D02 | moves by COMM2 / 8 within the size set by command 12 (wraps at 64); probably that plane's scroll |
| 14 | 0xFF8CE0 | VSRAM word 1 (vertical scroll, plane B) = COMM2 |
| 15 | 0xFF8E6E | sound: starts record COMM2 of a table at 0x900000 (16-byte records marked 'RM'); 0xFFFF, 0xFFFE, 0xFFFD are special cases |
| 16, 17 | 0xFF88BE | sound: plays sample COMM2 of the set chosen by command 24, on channel 0 / 1 (the command's low bit) |
| 18, 19 | 0xFF8974 | sound: channel 0 / 1 - its position (COMM2 x 32) and its volume (COMM0's low byte, 32 at most, scaled by the volume of command 32) |
| 20 | 0xFF90E6 | VRAM: COMM2 words of 0 from the pointer |
| 21 | 0xFF8B0C | COMM2 to 0xFFD5FE and a flag at 0xFFD5FC = 1: a value handed to the once-a-frame code |
| 22 | 0xFF8A48 | VSRAM word 0 (vertical scroll, plane A) = COMM2 |
| 23 | 0xFF87C2 | nothing: COMM0 cleared |
| 24 | 0xFF8A6A | sound: chooses the sample set - record COMM2 of the table at 0x900000 (marked 'RS'); 0xFFFF: none |
| 25 | 0xFF89DE | a Genesis sprite: number = COMM0's low byte & 0x7F, its words from COMM8 and COMM10, written into the sprite table in VRAM |
| 26 | 0xFF91B2 | the source for command 27: 0x880000 + COMM2 x 16 (the cart) |
| 27 | 0xFF9134 | VRAM: COMM2 words copied from that source to the pointer; the pointer advances |
| 28 | 0xFF91D8 | the 32X's bank register for the 68000 (0xA15104) = COMM2 & 3: which 1 MB of the cart the 68000 sees at 0x900000 |
| 29 | 0xFF8BC0 | COMM8 = the sum of 256 words of the cart from 0x880000 + COMM2 x 16 (a check) |
| 30 | 0xFF8B8C | **save, read**: COMM8 = byte COMM2 (0-2575) of the save's copy in work RAM (0xFF9C50, read from Sega's save RAM at boot) |
| 31 | 0xFF8B2C | **save, write**: the byte COMM8 at COMM2 (0-2575) into that copy, and to Sega's save RAM (0xA130F1 = 1, byte 0x200001 + 2 x COMM2, 0xA130F1 = 0) |
| 32 | 0xFF904C | sound: the two volumes (COMM2's bytes, 0xFF9936 / 0xFF9937), applied to the channels playing |
| 33-39 | 0xFF87C2 | nothing: COMM0 cleared |
| 40, 41, 42 | 0xFF884A | sound, channel 0 / 1 / 2 of the table at 0xFF9B80: COMM2 = 0xFFFF stops it (40 through its own routine at 0xFF9290); other COMM2 values go to 0xFF9366 (probably: start sample COMM2 there) |
| 43 | 0xFF87C2 | nothing: COMM0 cleared |
| 44, 45, 46 | 0xFF87D4 | sound: channel 0 / 1 / 2 of the table at 0xFF9B80 - its position (COMM2 x 16) and volume (as 18) |
| 47 | 0xFF8C70 | **music**: starts the `.ST` stream at cart 0x200000 / stops it (COMM2 = 0xFFFF) |

The template replaces 8, 30 / 31 and 47 (README). The Genesis VDP ones (5-7, 9, 10, 14, 20, 22, 25-27) and the
sound ones (15-19, 24, 32, 40-46) have no template equivalent yet: a game that keeps them adds them to
`md/md_main.s` as new COMM14 commands, or keeps its own 68000 program under the rules of docs/02.
