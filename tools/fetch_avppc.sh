#!/bin/sh
# The reference for the new port: Joshua-1248's native PC port of Alien vs Predator (Atari Jaguar), reconstructed C.
# Fetched into reference/avp_pc (ignored by git) at the commit this port was planned against. Its licence asserts no
# licence over the game-derived code: it is never copied into this repository.
set -e
DIR=$(dirname "$0")/../reference/avp_pc
REV=0be20a1d6567acbe4d6d096d7772bcb4614a1f39      # RE #52 R502, 26 Nov 2026
if [ ! -d "$DIR/.git" ]; then
  git clone https://github.com/Joshua-1248/Alien-V.S.-Predator-Atari-Jaguar-PC-Port "$DIR"
fi
git -C "$DIR" fetch -q origin
git -C "$DIR" checkout -q "$REV"
echo "reference/avp_pc at $REV"
echo "PC build: cmake -S $DIR -B build/avp_pc -G Ninja -DCMAKE_BUILD_TYPE=Release -DAVP_STRICT=ON -DAVP_BUILD_JAG_REFERENCE=ON"
echo "          ninja -C build/avp_pc avp_pc;  build/avp_pc/avp_pc --rom <your AVP.jag>"
