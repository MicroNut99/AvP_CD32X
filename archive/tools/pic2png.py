#!/usr/bin/env python3
"""Decode AvP 32X .PIC files to PNG (for looking at them on your own disk - never commit the output).

    python3 tools/pic2png.py <file.PIC>... 

.PIC: u16 width, u16 height (big-endian), 256 x u16 32X palette (BGR555, bit 15 the priority bit), width*height
8-bit pixels. Checked: P206 (320x240) and P205 (96x40) decode whole, sizes exact.
"""
import struct, sys
from PIL import Image

for f in sys.argv[1:]:
    d = open(f, 'rb').read()
    w, h = struct.unpack('>HH', d[:4])
    if len(d) != 4 + 512 + w * h:
        print(f, 'not a .PIC of this kind'); continue
    pal = struct.unpack('>256H', d[4:516])
    rgb = [((c & 31) * 255 // 31, (c >> 5 & 31) * 255 // 31, (c >> 10 & 31) * 255 // 31) for c in pal]
    im = Image.new('RGB', (w, h))
    im.putdata([rgb[p] for p in d[516:516 + w * h]])
    im.save(f + '.png')
    print(f, w, h)
