#!/usr/bin/env python3
"""build_duo.py - the dual-core cart: the render test (rtest, bank 0) and Tzar's AvP 32X (its MD+ build, banks 1-27),
one 14 MB ROM for the Mega EverDrive PRO; the test's pause menu has CORE to start Tzar's game.

    python3 tools/build_cd32x.py <Alien_vs_Predator_All.32x> <work> --mdp --base 1 --name AvP_T
    make -C rtest LEVEL=<level.bin>                       (rtest/build/AvP_RT3.32x: 512 KB, all of it in bank 0)
    python3 tools/build_duo.py rtest/build/AvP_RT3.32x <work>/AvP_T.32X <work>/AvP_T.cue <out_dir> [--name AvP_DUO]

Out: <out_dir>/<name>.32X, <name>.cue, <name>.bin (the MD+ music: the cue names the bin).
  - bank 0: the test, its header made the cart's: SEGA SSF (the EverDrive's SSF mapper), the ROM's end 0xDFFFFF,
    save RAM 0x200001-0x23FFFF (the EverDrive keeps all of bank 31 on the SD card as
    MEGA/gamedata/<name>.32X/bram.srm - BootCamp EDCD_SAVE=1, console 25 Oct 2026), the checksum.
  - banks 1-27: Tzar's build with --base 1 (its group table names banks 2-27, its 68000 module keeps window 0 at
    bank 1 and starts window 7 at bank 8).
  - bank 31 (the SD card's save): Tzar's save at 0 (avp_mdp.s), the test's settings at 0x10000 (rt_md.s).
All of it is game data: it stays on your own disk.
"""
import argparse, os, shutil, struct, sys
import numpy as np

BANK = 0x80000

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument('rtest'); ap.add_argument('tzar'); ap.add_argument('cue'); ap.add_argument('out')
ap.add_argument('--name', default='AvP_DUO')
a = ap.parse_args()
rt = open(a.rtest, 'rb').read()
tz = open(a.tzar, 'rb').read()
if len(rt) > BANK:
    sys.exit('the test is over 512 KB: it must be all in bank 0')
if len(tz) != 28 * BANK or tz[27 * BANK:] != b'\xff' * BANK:
    sys.exit("Tzar's build: 28 banks, the last empty (build_cd32x.py --mdp --base 1)")
if tz[0x2B060:0x2B061] != b'\x02':
    sys.exit("Tzar's build was not made with --base 1 (group 0 is not at bank 2)")
rom = bytearray(rt + b'\x00' * (BANK - len(rt)) + tz[:27 * BANK])
assert len(rom) == 28 * BANK
if rom[0x78000:0x80000] != b'\x00' * 0x8000:
    sys.exit('bank 0 + 0x78000: not the 32 KB of zeros the test draws for "no floor" (render.c R_BLACK)')
rom[0x100:0x110] = b'SEGA SSF        '
rom[0x1A0:0x1A8] = struct.pack('>2I', 0, 28 * BANK - 1)
rom[0x1B0:0x1BC] = b'RA' + bytes([0xF8, 0x20]) + struct.pack('>2I', 0x200001, 0x23FFFF)
w = np.frombuffer(bytes(rom[0x200:]), dtype='>u2')
rom[0x18E:0x190] = struct.pack('>H', int(w.sum(dtype=np.uint64)) & 0xFFFF)
os.makedirs(a.out, exist_ok=True)
open(os.path.join(a.out, a.name + '.32X'), 'wb').write(rom)
# the music: the same tracks, the cue renamed with the bin
cue = open(a.cue, 'rb').read()                         # (bytes: its CR LF line ends kept)
old = cue.split(b'"')[1]
shutil.copyfile(os.path.join(os.path.dirname(a.cue), old.decode()), os.path.join(a.out, a.name + '.bin'))
open(os.path.join(a.out, a.name + '.cue'), 'wb').write(cue.replace(old, (a.name + '.bin').encode()))
print(f'{a.name}.32X: {len(rom)} bytes (bank 0 the test, banks 1-27 Tzar), {a.name}.cue / .bin')
