#!/usr/bin/env python3
"""mkrom.py - the 14 MB ROM for the Mega EverDrive PRO: the program in bank 0, the game's data in banks 1-27.

    python3 tools/mkrom.py <code.bin> <data.txt> <out.32X> [--title "AVP MD+ TEMPLATE"]

data.txt: one line per file, "bank offset file" (# comments); the file is relative to data.txt's folder.
What it makes sure of (docs/02_RULES.md):
  - 28 banks of 512 KB = 14 MB: the EverDrive PRO's pages 0-6. Page 7 (banks 28-31) is the EverDrive's - bank 31 is
    the save. Unused space is 0xFF.
  - 0x03F7F6-0x03FFFF of bank 0 is left free: MD+'s registers appear there while it is open (krikzz mdp.sv; the
    open also writes 0xCD54 to 0x03F7FA). The program (bank 0 from 0) must end before 0x03F7F6.
  - the header: "SEGA SSF" (the EverDrive's SSF mapper: banks into the 8 windows), the ROM's end 0xDFFFFF, save RAM
    0x200001-0x23FFFF declared (the EverDrive then keeps all of bank 31 on the SD card as
    MEGA/gamedata/<this file's name>/bram.srm - BootCamp EDCD_SAVE=1, console 25 Oct 2026), the title, the checksum.
"""
import argparse, os, struct, sys

BANK = 0x80000
HOLE = (0x03F7F6, 0x040000)

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument('code'); ap.add_argument('data'); ap.add_argument('out')
ap.add_argument('--title', default='AVP MD+ TEMPLATE')
a = ap.parse_args()

rom = bytearray(b'\xff' * 28 * BANK)
code = open(a.code, 'rb').read()
if len(code) > HOLE[0]:
    sys.exit(f'the program is {len(code)} bytes: it must end before 0x{HOLE[0]:06X} (MD+), the rest goes in banks 1-27')
rom[:len(code)] = code
used = [(0, len(code), 'the program')]
base = os.path.dirname(os.path.abspath(a.data))
for ln in open(a.data):
    ln = ln.split('#')[0].split()
    if not ln:
        continue
    bank, ofs, name = int(ln[0], 0), int(ln[1], 0), ln[2]
    blob = open(os.path.join(base, name), 'rb').read()
    at = bank * BANK + ofs
    if not 0 <= bank <= 27:
        sys.exit(f'{name}: bank {bank} - banks 0-27 only (28-31 are the EverDrive\'s)')
    if ofs + len(blob) > BANK:
        sys.exit(f'{name}: {len(blob)} bytes at 0x{ofs:X} run past the end of bank {bank} (512 KB)')
    if bank == 0 and at < HOLE[1] and at + len(blob) > HOLE[0]:
        sys.exit(f'{name}: over 0x03F7F6-0x03FFFF of bank 0 (MD+)')
    for s, e, other in used:
        if at < e and at + len(blob) > s:
            sys.exit(f'{name} overlaps {other}')
    rom[at:at + len(blob)] = blob
    used.append((at, at + len(blob), name))
    print(f'bank {bank:2d} + 0x{ofs:05X}: {name} ({len(blob)} bytes)')
title = a.title.upper().encode('ascii')[:48].ljust(48)
rom[0x100:0x110] = b'SEGA SSF        '
rom[0x120:0x150] = title
rom[0x150:0x180] = title
rom[0x1A0:0x1A8] = struct.pack('>2I', 0, 28 * BANK - 1)
rom[0x1B0:0x1BC] = b'RA' + bytes([0xF8, 0x20]) + struct.pack('>2I', 0x200001, 0x23FFFF)
s = 0
for i in range(0x200, len(rom), 2):
    s += rom[i] << 8 | rom[i + 1]
rom[0x18E:0x190] = struct.pack('>H', s & 0xFFFF)
open(a.out, 'wb').write(rom)
print(f'{a.out}: 14 MB, the program {len(code)} bytes in bank 0')
