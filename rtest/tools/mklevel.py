#!/usr/bin/env python3
"""mklevel.py - one AvP level for the 32X renderer test, from tools/avp_dump's output (the user's AVP.jag).

    python3 tools/mklevel.py <dump_dir> <level 1-15> <out.bin>

Out (big-endian, 32X-ready; game data - it stays in the work folder):
  0x0000  'AVPL', w, h (u16), ntex (u16), pad
  0x0010  wall_tex[256] (u8: texture index, 0xFF none), flat_tex[256] (u8)
  0x0210  palette[256] (u16, 32X BGR555)
  0x0410  light[32][256] (u8): light 0 = full, 31 = darkest (CRY intensity minus 4 per step, as MAZE1's IINC)
  0x2410  maze: w*h cells of 8 bytes (left, top, right, bottom walls, ceiling, floor, two door bytes)
  then    textures: ntex x 128 x 128 bytes; walls stored column by column, flats row by row
"""
import struct, sys, os
from PIL import Image

dump, level, out = sys.argv[1], int(sys.argv[2]), sys.argv[3]
MAZE_FILE = {1: 87}   # the PC port's choice for logical level 1 ("Using maze candidate 0: file index 87")
tables = [l.split() for l in open(os.path.join(dump, 'tables.txt'))]
wall_fid = {int(b): int(c) for a, lv, b, c, *_ in tables if a == 'wall' and int(lv) == level}
flat_fid = {int(b): int(c) for a, lv, b, c, *_ in tables if a == 'flat' and int(lv) == level}
d = open(os.path.join(dump, 'file%03d.GZIP' % MAZE_FILE[level]), 'rb').read()
w, h = struct.unpack('>HH', d[:4]); maze = d[8:8 + w * h * 8]

used_w = sorted({maze[i * 8 + k] for i in range(w * h) for k in range(4)} - {0})
used_f = sorted({maze[i * 8 + k] for i in range(w * h) for k in (4, 5)} - {0})
def panel(fid):
    b = open(os.path.join(dump, 'panel%02d.rgb' % fid), 'rb').read()
    pw, ph = struct.unpack('<ii', b[:8])
    return Image.frombytes('RGB', (pw, ph), b[8:]).resize((128, 128))
texs, tex_of_fid = [], {}
def tex_index(fid, kind):
    k = (fid, kind)
    if k not in tex_of_fid:
        tex_of_fid[k] = len(texs); texs.append((kind, panel(fid)))
    return tex_of_fid[k]
wall_tex = [0xFF] * 256; flat_tex = [0xFF] * 256
for c in used_w:
    if c in wall_fid: wall_tex[c] = tex_index(wall_fid[c], 'w')
for c in used_f:
    if c in flat_fid: flat_tex[c] = tex_index(flat_fid[c], 'f')

# one palette for the level: median cut over every texture, at full light and at half light (so the dark end of the
# light tables has colours to land on); index 0 kept black
sheet = Image.new('RGB', (128 * len(texs), 256))
for i, (_, im) in enumerate(texs):
    sheet.paste(im, (128 * i, 0)); sheet.paste(im.point(lambda v: v // 2), (128 * i, 128))
q = sheet.quantize(colors=255, method=Image.Quantize.MEDIANCUT)
pal = [(0, 0, 0)] + [tuple(q.getpalette()[3 * i:3 * i + 3]) for i in range(255)]
import numpy as np
P = np.array(pal, dtype=np.int32)
def nearest(rgb):                      # rgb: (n,3) -> palette index (n,)
    dd = ((rgb[:, None, :] - P[None, :, :]) ** 2).sum(axis=2)
    return dd.argmin(axis=1).astype(np.uint8)
light = np.zeros((32, 256), dtype=np.uint8)
Y = np.maximum(P.max(axis=1), 1)
for l in range(32):
    ny = np.maximum(Y - 4 * l, 0)
    light[l] = nearest((P * ny[:, None] // Y[:, None]).astype(np.int32))
texbytes = b''
for kind, im in texs:
    idx = nearest(np.array(im, dtype=np.int32).reshape(-1, 3)).reshape(128, 128)   # [y][x]
    texbytes += (idx.T if kind == 'w' else idx).tobytes()
pal32 = b''.join(struct.pack('>H', (b >> 3) << 10 | (g >> 3) << 5 | (r >> 3)) for r, g, b in pal)
hdr = b'AVPL' + struct.pack('>HHH', w, h, len(texs)) + b'\0' * 6
blob = hdr + bytes(wall_tex) + bytes(flat_tex) + pal32 + light.tobytes() + maze + texbytes
assert len(hdr) + 512 + 512 + 8192 == 0x2410
open(out, 'wb').write(blob)
print(f'level {level}: {w}x{h}, {len(texs)} textures, {len(blob)} bytes; walls {used_w}; flats {used_f}')
