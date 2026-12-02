#!/usr/bin/env python3
"""Build AvP CD32X from the AvP 32X ROM: a 14 MB cart for the Mega EverDrive PRO, and the disc with its music.

    python3 tools/build_cd32x.py <Alien_vs_Predator_All.32x> <out_dir> [--name AvP_CD32X]
    python3 tools/build_cd32x.py <Alien_vs_Predator_All.32x> <out_dir> --mdp [--name AvP_MDP]

What it does (README.md, "The CD32X build"):
  1. The cart: the game's groups repacked into banks 0-26 (28 banks = pages 0-6; page 7 never used). The three
     music groups (.ST: title, select, ending) are left out: they become CD audio tracks. Their rows in the group
     table now name one bank each (a marker the 68000 recognises), so the game's own code still runs unchanged.
  2. The 68000: src/avp_md.s at cart 0x060000, and six patches into the game's 68000 program (reset, command 8,
     command 47, the once-a-frame work, the save's load and its writes) plus one into the SH2's play_music; the
     Sub-CPU program src/avp_sub.s inside it. The save goes to the Sega CD's backup RAM.
  3. The disc: track 1 data (a README only), track 2 title, 3 select, 4 ending - made from the game's own .ST
     music (8-bit PCM at 9,003 Hz). The levels have no music: in the Jaguar game too, they have only the effects.
--mdp: the MD+ build (README.md, "The MD+ build"): the same cart and disc image, but src/avp_mdp.s in place of
avp_md.s - the music from the EverDrive PRO's SD card through MD+, the save in the EverDrive's bank 31 (its .srm),
the Sega CD never started (no reset or once-a-frame patch). F234.PIC moves out of 0x03F7F6-0x03FFFF (MD+'s registers).
Out: <out_dir>/<name>.32X, <name>.cue, <name>.bin. All of it is game data: it stays on your own disk.
"""
import argparse, os, struct, subprocess, sys, tempfile, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
BANK = 0x80000
GROUPS_AT, DIR_AT = 0x2B060, 0x2B0B0
BLOB_AT, BLOB_RAM = 0xF5A, 0xFF8000            # the game's 68000 program: cart 0xF5A -> work RAM 0xFF8000
MOD_AT, MOD_68K = 0x060000, 0x8E0000           # src/avp_md.s: cart 0x060000, the 68000 sees 0x8E0000
ST_RATE = 9003                                 # 23,011,360 Hz / (PWM cycle 1279 - 1) / 2: the 68000 mixer's rate
MUSIC = {12: ('TITLE.ST', 2, 1), 13: ('SELECT.ST', 3, 1), 14: ('ENDING.ST', 4, 2)}   # group: file, track, how
AS = 'm68k-linux-gnu-as'; LD = 'm68k-linux-gnu-ld'; OC = 'm68k-linux-gnu-objcopy'; NM = 'm68k-linux-gnu-nm'


def patch(d, at, old, new):
    if bytes(d[at:at + len(old)]) != old:
        sys.exit(f'patch at {at:#x}: expected {old.hex()}, found {bytes(d[at:at + len(old)]).hex()}')
    assert len(new) <= len(old)
    d[at:at + len(new)] = new


def blob(addr):                                # cart offset of a work-RAM address of the game's 68000 program
    return BLOB_AT + addr - BLOB_RAM


def read_tables(d):
    groups = {g: tuple(d[GROUPS_AT + 4 * g:GROUPS_AT + 4 * g + 3]) for g in range(19)}
    files, o = [], DIR_AT
    while True:
        n = d[o:o + 14].split(b'\0')[0]
        if not n or not all(32 < c < 127 for c in n):
            break
        g, a, s = struct.unpack('>HII', d[o + 14:o + 24])
        files.append((n.decode(), g, a, s)); o += 24
    return groups, files


SH_AS = os.environ.get('SH_AS', 'sh4-linux-gnu-as')     # any GNU as for SH: --isa=sh2 --big
SH_LD = os.environ.get('SH_LD', 'sh4-linux-gnu-ld')
SH_OC = os.environ.get('SH_OC', 'sh4-linux-gnu-objcopy')
SH_NM = os.environ.get('SH_NM', 'sh4-linux-gnu-nm')
PAL_AT = 0x070000                              # src/avp_pal.s: bank 0 + 0x70000 (free), SH2 0x02070000


def assemble_pal(tmp):
    run = lambda *a: subprocess.run(a, check=True, cwd=tmp)
    run(SH_AS, '--isa=sh2', '--big', '-o', 'pal.o', os.path.join(ROOT, 'src', 'avp_pal.s'))
    run(SH_LD, '-EB', '-Ttext', hex(0x02000000 + PAL_AT), '-o', 'pal.elf', 'pal.o')
    run(SH_OC, '-O', 'binary', 'pal.elf', 'pal.bin')
    sym = {}
    for line in subprocess.run([SH_NM, os.path.join(tmp, 'pal.elf')], capture_output=True, text=True).stdout.splitlines():
        p = line.split()
        if len(p) == 3:
            sym[p[2]] = int(p[0], 16)
    return open(os.path.join(tmp, 'pal.bin'), 'rb').read(), sym


def palette_fix(rom, tmp):
    """the black dots (src/avp_pal.s): every palette writer to the fade's copy at 0x6025D18, the copy committed
    to the palette at the start of each vertical blank the frame swaps wait for"""
    mode = os.environ.get('AVP_PALFIX', 'all')   # (a test: 'lits' the writers only, 'swaps' the swaps only, 'off')
    if mode == 'off':
        return
    code, sym = assemble_pal(tmp)
    assert rom[PAL_AT:PAL_AT + len(code)] == b'\xff' * len(code), 'bank 0 + 0x70000 is not free'
    rom[PAL_AT:PAL_AT + len(code)] = code
    L = lambda v: struct.pack('>I', v)
    for at, old, new in () if mode.startswith('swap') else ((0x5BF4, 0x20004200, 0x06025D18), (0x5BF8, 0x200041FE, 0x06025D16),   # the picture loader
                         (0x6CA0, 0x20004200, 0x06025D18), (0x6CA4, 0x200041FE, 0x06025D16),   # the level's
                         (0xC93C, 0x20004200, 0x06025D18), (0xC940, 0x20004202, 0x06025D1A),   # the start-up ramp
                         (0x4E70, 0x20004200, 0x06025D18),                                      # the start-up clear
                         (0xC194, 0x200041FE, 0x06025D16)):                                     # the fade's 2nd store
        patch(rom, at, L(old), L(new))
    if mode == 'lits':
        return
    # the frame swaps: mov.l @(1,pc),rN; jmp @rN; nop (; nop); the stub's address
    only = mode[4:] if mode.startswith('swap') and len(mode) == 5 else '1234'   # (a test: 'swap1'... one swap)
    # (0x2004D5E, not 0x2004D5A: 0x2004DB4 branches to 0x2004D5E with r0 = r8; r1 is free there)
    if '1' in only: patch(rom, 0x4D5E, bytes.fromhex('ca01290168a1688d0009'), bytes.fromhex('d101412b0009') + L(sym['_s1']))
    if '2' in only: patch(rom, 0x4E98, bytes.fromhex('d2072271613161 1d'.replace(' ', '')) + bytes.fromhex('6021c901'),
          bytes.fromhex('d201422b00090009') + L(sym['_s2']))
    if '3' in only:
        patch(rom, 0x4ECE, bytes.fromhex('d2086021c9013010'), bytes.fromhex('d001402b0009') + L(sym['_s3'])[:2])
        rom[0x4ED6:0x4ED8] = L(sym['_s3'])[2:]
    if '4' in only:
        patch(rom, 0x4F06, bytes.fromhex('d2076021c9013010'), bytes.fromhex('d001402b0009') + L(sym['_s4'])[:2])
        rom[0x4F0E:0x4F10] = L(sym['_s4'])[2:]


def assemble(tmp, mdp=False, base=0):
    src = os.path.join(ROOT, 'src')
    b = os.path.join(tmp, 'build'); os.makedirs(b, exist_ok=True)
    run = lambda *a: subprocess.run(a, check=True, cwd=tmp)
    asm = [AS, '-m68000', '--register-prefix-optional']
    if mdp:
        run(*asm, '--defsym', f'W0BANK={base}', '-o', 'build/md.o', os.path.join(src, 'avp_mdp.s'))
        run(LD, '-Ttext', hex(MOD_68K), '-e', '_start', '-o', 'build/md.elf', 'build/md.o')
    else:
        run(*asm, '-o', 'build/sub.o', os.path.join(src, 'avp_sub.s'))
        run(LD, '-Ttext', '0x6000', '-o', 'build/sub.elf', 'build/sub.o')
        run(OC, '-O', 'binary', 'build/sub.elf', 'build/avp_sub.bin')
        test = ['--defsym', 'TESTSAVE=1'] if os.environ.get('AVP_TESTSAVE') == '1' else []   # a test build only
        run(*asm, *test, '-I', tmp, '-o', 'build/md.o', os.path.join(src, 'avp_md.s'))
        run(*asm, '-o', 'build/kos.o', os.path.join(src, 'kos.s'))
        run(LD, '-Ttext', hex(MOD_68K), '-e', '_start', '-o', 'build/md.elf', 'build/md.o', 'build/kos.o')
    run(OC, '-O', 'binary', 'build/md.elf', 'build/md.bin')
    sym = {}
    for line in subprocess.run([NM, os.path.join(b, 'md.elf')], capture_output=True, text=True).stdout.splitlines():
        p = line.split()
        if len(p) == 3:
            sym[p[2]] = int(p[0], 16)
    return open(os.path.join(b, 'md.bin'), 'rb').read(), sym


def st_to_wav(data, path, loops):
    """an .ST stream (header 'ST', samples, loop point, 0; 8-bit unsigned) -> 44.1 kHz 16-bit stereo; the part
    after the loop point repeated `loops` more times (a CD track repeats from its start, the game from the loop)"""
    n, loop = struct.unpack('>II', data[4:12])
    s = np.frombuffer(data[16:16 + n], dtype=np.uint8).astype(np.float64) - 128.0
    if loop and loops:
        s = np.concatenate([s] + [s[loop:]] * loops)
    t = np.arange(int(len(s) * 44100 / ST_RATE)) * (ST_RATE / 44100)
    y = np.interp(t, np.arange(len(s)), s) * 200.0
    y = np.clip(y, -32768, 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(44100)
        w.writeframes(np.repeat(y, 2).tobytes())
    return len(y) / 44100


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('rom'); ap.add_argument('out')
    ap.add_argument('--name')
    ap.add_argument('--mdp', action='store_true', help='the MD+ build: SD-card music, bank-31 save, no Sega CD')
    ap.add_argument('--base', type=int, default=0, help='--mdp: this ROM in the cart from bank BASE (1: the dual-core cart)')
    a = ap.parse_args()
    a.name = a.name or ('AvP_MDP' if a.mdp else 'AvP_CD32X')
    d = open(a.rom, 'rb').read()
    if len(d) != 34 * BANK or d[0x180:0x18C] != b'GM AVP32X-00':
        sys.exit('not the 17 MB AvP 32X ROM (GM AVP32X-00) this tool knows')
    groups, files = read_tables(d)
    os.makedirs(a.out, exist_ok=True)

    # 1. the banks: 0 stays, then every group but the music in group order
    new_of, nb = {0: 0}, 1
    for g in range(19):
        if g in MUSIC:
            continue
        first, count, slot = groups[g]
        for k in range(count):
            new_of[first + k] = nb; nb += 1
    assert nb + a.base <= 28, nb
    rom = bytearray(b'\xff' * 28 * BANK)
    for old, new in new_of.items():
        rom[new * BANK:(new + 1) * BANK] = d[old * BANK:(old + 1) * BANK]
    for g in range(19):
        first, count, slot = groups[g]
        if g in MUSIC:
            row = (0, 0, 4)                      # no banks: map_group maps nothing (its loop runs 0 times)
        else:
            row = (new_of[first] + a.base, count, slot)   # (--base: where the bank will be in the cart)
        rom[GROUPS_AT + 4 * g:GROUPS_AT + 4 * g + 3] = bytes(row)
    rom[0x1A4:0x1A8] = struct.pack('>I', 28 * BANK - 1)          # the ROM's end in the header

    # 2. the 68000
    with tempfile.TemporaryDirectory() as tmp:
        mod, sym = assemble(tmp, a.mdp, a.base)
    if len(mod) > 0x10000:
        sys.exit('the 68000 module is too big')
    if rom[MOD_AT:MOD_AT + len(mod)] != b'\xff' * len(mod) and any(rom[MOD_AT:MOD_AT + len(mod)]):
        sys.exit('cart 0x060000 is not free')
    st = b''.join(bytes((g, MUSIC[g][1], MUSIC[g][2])) for g in (12, 13, 14)) + b'\xff'
    mod = bytearray(mod)
    for name, t in (('st_table', st),):
        o = sym[name] - MOD_68K
        mod[o:o + len(t)] = t
    rom[MOD_AT:MOD_AT + len(mod)] = mod
    J = lambda target: b'\x4e\xf9' + struct.pack('>I', target)         # jmp abs.l
    JS = lambda target: b'\x4e\xb9' + struct.pack('>I', target)        # jsr abs.l
    # the SH2's play_music (0x0200E57C): its cmd 47 sends the music's group (r8) in place of the volume 22
    patch(rom, 0xE5C8, bytes.fromhex('e516'), bytes.fromhex('6583'))
    if not a.mdp:                                # the Sega CD's start, and its once-a-frame level 2
        patch(rom, 0x82A, bytes.fromhex('7000323c3fff'), J(sym['cd_boot']))
        patch(rom, blob(0xFF9740), bytes.fromhex('4a79ffffc768'), JS(sym['hook_vb']))
    patch(rom, blob(0xFF8C70), bytes.fromhex('207c00a15122'), J(sym['hook47']))
    # the save: its read at boot (Sega's SRAM, RV = 0: never worked with the 32X on) -> the backup RAM, then on at
    # 0xFF992C; command 31's SRAM write -> mark it for the backup RAM, then on at 0xFF8B80 (COMM0 = 0, done)
    patch(rom, blob(0xFF9900), bytes.fromhex('13fc000100a130f1'), JS(sym['cd_load']) + bytes.fromhex('6024'))
    patch(rom, blob(0xFF8B52), bytes.fromhex('13fc000100a130f1'), JS(sym['cd_dirty']) + bytes.fromhex('6026'))
    if a.mdp:                                    # command 30 (a save byte read): the save from bank 31 the first time
        patch(rom, blob(0xFF8B8C), bytes.fromhex('303900a15122'), JS(sym['cd_first']))
    # command 8: jsr hook8 (d1 = bank, a1 = the slot's register), then the write with RV = 1, COMM0 = 0, done
    old8 = rom[blob(0xFF8FAC):blob(0xFF8FAC) + 38]
    if bytes(old8[:6]) != bytes.fromhex('323900a15122') or bytes(old8[-4:]) != bytes.fromhex('6000f7fa'):
        sys.exit('command 8 is not where it was')
    new8 = (JS(sym['hook8']) + bytes.fromhex('08f9000000a15107') + bytes.fromhex('3281')
            + bytes.fromhex('08b9000000a15107') + bytes.fromhex('33fc000000a15120') + bytes.fromhex('6000f7fc')
            + bytes.fromhex('4e71'))
    assert len(new8) == 38
    rom[blob(0xFF8FAC):blob(0xFF8FAC) + 38] = new8
    if a.mdp:
        # MD+ reads its registers at 0x03F7F6-0x03FFFF of window 0 while open: F234.PIC (the only file there,
        # 0x03EAE0-0x0464E4; named only by its directory entry) moves to bank 0's free 0x058000-0x05FFFF
        e = next(o for o in range(DIR_AT, DIR_AT + 24 * 200, 24) if rom[o:o + 9] == b'F234.PIC\0')
        g, addr, size = struct.unpack('>HII', rom[e + 14:e + 24])
        assert (g, addr, size) == (255, 0x0203EAE0, 0x7A04), (g, hex(addr), size)
        assert rom[0x058000:0x058000 + size] == b'\xff' * size
        rom[0x058000:0x058000 + size] = rom[0x03EAE0:0x03EAE0 + size]
        rom[e + 16:e + 20] = struct.pack('>I', 0x02058000)
        # the save RAM declared as the BootCamp's EDCD_SAVE=1 (console, 25 Oct 2026: the OS keeps all 256 KB of bank 31)
        rom[0x1B0:0x1BC] = b'RA' + bytes([0xF8, 0x20]) + struct.pack('>2I', 0x200001, 0x23FFFF)
        with tempfile.TemporaryDirectory() as tmp:
            palette_fix(rom, tmp)
    # the header checksum (0x18E), as the Mega Drive's: the words from 0x200 on
    w = np.frombuffer(bytes(rom[0x200:]), dtype='>u2')
    rom[0x18E:0x190] = struct.pack('>H', int(w.sum(dtype=np.uint64)) & 0xFFFF)
    open(os.path.join(a.out, a.name + '.32X'), 'wb').write(rom)

    # 3. the disc
    with tempfile.TemporaryDirectory() as tmp:
        byname = {f[0]: f for f in files}
        def file_bytes(n):
            _, g, addr, size = byname[n]
            first, count, slot = groups[g]
            at = first * BANK + (addr - 0x02000000 - slot * BANK)
            return d[at:at + size]
        tracks = []
        for g, loops in ((12, 2), (13, 150), (14, 0)):
            p = os.path.join(tmp, f'track{MUSIC[g][1]:02d}.wav')
            secs = st_to_wav(file_bytes(MUSIC[g][0]), p, loops)
            print(f'track {MUSIC[g][1]}: {MUSIC[g][0]} {secs:.0f} s')
            tracks.append(p)
        iso_dir = os.path.join(tmp, 'iso'); os.makedirs(iso_dir)
        open(os.path.join(iso_dir, 'README.TXT'), 'w').write(
            f'AvP CD32X - the music disc. Start {a.name}.32X from the Mega EverDrive PRO.\r\n')
        iso = os.path.join(tmp, 'data.iso')
        subprocess.run(['genisoimage', '-quiet', '-V', 'AVP_CD32X', '-o', iso, iso_dir], check=True)
        with open(iso, 'r+b') as f:                  # 600 sectors (8 s): a Red Book track is at least 4 s
            f.truncate(max(os.path.getsize(iso), 600 * 2048))
        subprocess.run([sys.executable, os.path.join(HERE, 'make_mixed_cd2.py'), iso, *tracks,
                        '--out', os.path.join(a.out, a.name)], check=True)
    print('cart: banks', nb, 'of 28')


if __name__ == '__main__':
    main()
