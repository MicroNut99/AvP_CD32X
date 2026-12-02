#!/usr/bin/env python3
"""mktones.py - test music for the placeholder: N WAV files of a few seconds of tones (no game data).
    python3 tools/mktones.py <out_dir> [N=3]"""
import math, os, struct, sys, wave
out = sys.argv[1]; n = int(sys.argv[2]) if len(sys.argv) > 2 else 3
os.makedirs(out, exist_ok=True)
for t in range(n):
    notes = [220 * 2 ** ((t * 4 + k) / 12) for k in (0, 4, 7, 12)]
    with wave.open(os.path.join(out, 'track%02d.wav' % (t + 2)), 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(44100)
        fr = bytearray()
        for i in range(44100 * 6):
            f = notes[(i // 11025) % 4]
            v = int(6000 * math.sin(2 * math.pi * f * i / 44100))
            fr += struct.pack('<hh', v, v)
        w.writeframes(bytes(fr))
    print('track%02d.wav' % (t + 2))
