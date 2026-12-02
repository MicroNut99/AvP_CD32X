#!/usr/bin/env python3
"""mkmusic.py - the MD+ music: WAV files -> <name>.cue + <name>.bin, to sit beside <name>.32X on the SD card.

    python3 tools/mkmusic.py <name> track02.wav [track03.wav ...]

The EverDrive PRO's OS turns MD+ on for a ROM started with a .cue of the same name beside it, and plays the cue's
tracks from the SD card when the game asks (cart.h mdp_play(track, repeat)). Track 1 is a small data track (as on
a CD; MD+ plays tracks 2 on), the WAVs are tracks 2, 3, ... The WAVs: 16-bit, 44.1 kHz, stereo (else: ffmpeg -i in
-ar 44100 -ac 2 -sample_fmt s16 out.wav). The disc image is made by make_mixed_cd2.py (from the CD32X-BootCamp).
"""
import os, subprocess, sys, tempfile

if len(sys.argv) < 3:
    sys.exit(__doc__)
name, wavs = sys.argv[1], sys.argv[2:]
here = os.path.dirname(os.path.abspath(__file__))
with tempfile.TemporaryDirectory() as tmp:
    iso = os.path.join(tmp, 'data.iso')
    text = ('MD+ music for %s.32X - start the .32X from the Mega EverDrive PRO.\r\n' % os.path.basename(name)).encode()
    open(iso, 'wb').write(text + b'\0' * (600 * 2048 - len(text)))      # 600 sectors: 8 s, a track is >= 4 s
    subprocess.run([sys.executable, os.path.join(here, 'make_mixed_cd2.py'), iso, *wavs, '--out', name], check=True)
