# The 14 MB MD+ template for the 32X on the Mega EverDrive PRO.
#   make                          -> build/<NAME>.32X (GAME=placeholder: the template's own test game)
#   make GAME=avp NAME=AvP TITLE="ALIEN VS PREDATOR"
#   make music NAME=AvP WAVS="music/*.wav"   -> build/<NAME>.cue + .bin (MD+: put them beside the .32X)
# Toolchain: sh-elf GCC (GENDEV/bin/sh-elf-*) and binutils for m68k (m68k-elf-* or m68k-linux-gnu-*). README.md.
GENDEV  ?= /opt/shelf
GAME    ?= placeholder
NAME    ?= Template
TITLE   ?= AVP MD+ TEMPLATE
M68K    ?= m68k-linux-gnu-
WAVS    ?=
PREFIX   = $(GENDEV)/bin/sh-elf-
CC       = $(PREFIX)gcc
AS       = $(PREFIX)as
OBJC     = $(PREFIX)objcopy
GDIR     = game/$(GAME)
CFLAGS   = -c -std=gnu11 -m2 -mb -O2 -Wall -Wno-unused-parameter -D__32X__ -DMARS -fomit-frame-pointer -fno-common \
           -ffunction-sections -fdata-sections -fno-builtin -ffreestanding -Ish2 -Igame -I$(GDIR)
LDFLAGS  = -T sh2/mars-ssf.ld -Wl,-Map=build/output.map -nostdlib -Wl,--gc-sections
LIB_C    = cart text menu start font marshw libc
GAME_C   = $(basename $(notdir $(wildcard $(GDIR)/*.c)))
GAME_S   = $(basename $(notdir $(wildcard $(GDIR)/*.s)))
OBJS     = build/crt0.o $(addprefix build/lib_,$(addsuffix .o,$(LIB_C))) build/sh2_fixed.o \
           $(addprefix build/game_,$(addsuffix .o,$(GAME_C) $(GAME_S)))

all: build/$(NAME).32X
build:
	mkdir -p build
build/md_main.bin: md/md_main.s | build
	$(M68K)as -m68000 --register-prefix-optional -o build/md_main.o $<
	$(M68K)ld -Ttext 0x880800 -e _start -o build/md_main.elf build/md_main.o
	$(M68K)objcopy -O binary build/md_main.elf $@
build/crt0.o: sh2/crt0.s build/md_main.bin | build
	$(AS) --big --isa=sh2 -Ibuild $< -o $@
build/sh2_fixed.o: sh2/sh2_fixed.s | build
	$(AS) --big --isa=sh2 $< -o $@
build/lib_%.o: sh2/%.c $(wildcard sh2/*.h) | build
	$(CC) $(CFLAGS) $< -o $@
build/game_%.o: $(GDIR)/%.c $(wildcard sh2/*.h) $(wildcard $(GDIR)/*.h) | build
	$(CC) $(CFLAGS) $< -o $@
build/game_%.o: $(GDIR)/%.s | build
	$(AS) --big --isa=sh2 -I$(GDIR) $< -o $@
build/code.elf: $(OBJS)
	$(CC) $(LDFLAGS) $(OBJS) -lgcc -o $@
build/$(NAME).32X: build/code.elf $(GDIR)/data.txt
	$(OBJC) -O binary build/code.elf build/code.bin
	python3 tools/mkrom.py build/code.bin $(GDIR)/data.txt $@ --title "$(TITLE)"
music:
	python3 tools/mkmusic.py build/$(NAME) $(WAVS)
clean:
	rm -rf build
.PHONY: all music clean
