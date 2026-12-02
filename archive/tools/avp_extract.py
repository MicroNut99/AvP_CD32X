#!/usr/bin/env python3
"""Take apart the Alien vs Predator 32X ROM (TZAR, 2026.NOV, GM AVP32X-00, 17,825,792 bytes).

    python3 tools/avp_extract.py <rom.32x> <out_dir>

Writes every file of the ROM's directory into <out_dir>/files/, the SH2 start-up image (the 0x764 bytes the 32X
copies to SDRAM) and the 68000's work-RAM program to <out_dir>/code/, and <out_dir>/manifest.txt (file, group, window
address, ROM offset, size). The output is game data: it stays on your own disk (.gitignore), never in a repository.

The layout (README.md, "How the ROM is put together"):
  0x2B060  19 groups x 4 bytes: first 512 KB bank, bank count, window slot (x 0x80000), 0
  0x2B0B0  the directory, 24 bytes an entry: name[14] (NUL-padded), u16 group (255: bank 0, fixed),
           u32 address as the SH2 sees it (0x02000000 + window offset), u32 size - big-endian
  ROM offset = bank * 0x80000 + (window offset - slot * 0x80000)
"""
import os, struct, sys

GROUPS_AT, DIR_AT, BANK = 0x2B060, 0x2B0B0, 0x80000


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    rom, out = sys.argv[1], sys.argv[2]
    d = open(rom, 'rb').read()
    if d[0x100:0x108] != b'SEGA SSF' or d[0x180:0x18C] != b'GM AVP32X-00':
        sys.exit('not the AvP 32X ROM this tool knows (header at 0x100 / 0x180 differs)')
    groups = {}
    for g in range(19):
        b, c, s, _ = d[GROUPS_AT + 4 * g:GROUPS_AT + 4 * g + 4]
        groups[g] = (b, c, s)
    os.makedirs(os.path.join(out, 'files'), exist_ok=True)
    os.makedirs(os.path.join(out, 'code'), exist_ok=True)
    rows, o = [], DIR_AT
    while True:
        name = d[o:o + 14].split(b'\0')[0]
        if not name or not all(32 < c < 127 for c in name):
            break
        g, addr, size = struct.unpack('>HII', d[o + 14:o + 24])
        o += 24
        win = addr - 0x02000000 if addr >= 0x02000000 else addr
        if g == 255:
            at = win
        else:
            b, c, s = groups[g]
            rel = win - s * BANK
            if rel < 0 or rel + size > c * BANK:
                sys.exit(f'{name.decode()}: outside group {g}')
            at = b * BANK + rel
        open(os.path.join(out, 'files', name.decode()), 'wb').write(d[at:at + size])
        rows.append((name.decode(), g, win, at, size))
    # the 32X start-up image (header 0x3D4 source, 0x3DC size) and the 68000's program (copied to 0xFF8000)
    src, _, size = struct.unpack('>III', d[0x3D4:0x3E0])
    open(os.path.join(out, 'code', 'sh2_sdram_0x06000000.bin'), 'wb').write(d[src:src + size])
    open(os.path.join(out, 'code', 'bank0.bin'), 'wb').write(d[:BANK])
    open(os.path.join(out, 'code', 'm68k_ram_0xFF8000.bin'), 'wb').write(d[0xF5A:0xF5A + 7020])
    with open(os.path.join(out, 'manifest.txt'), 'w') as m:
        for g, (b, c, s) in groups.items():
            m.write(f'group {g:2d}: banks {b:2d}-{b + c - 1:2d} (ROM {b * BANK:#09x}) at window {s * BANK:#08x}\n')
        for r in rows:
            m.write('%-14s group %3d  window %#08x  rom %#09x  size %8d\n' % r)
    print(f'{len(rows)} files, {sum(r[4] for r in rows):,} bytes -> {out}')


if __name__ == '__main__':
    main()
