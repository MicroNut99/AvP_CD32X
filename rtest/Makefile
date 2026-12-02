# AvP CD32X renderer test (RT3)
#   make LEVEL=<level.bin from tools/mklevel.py>        -> build/AvP_RT1.32x
# The toolchain: sh-elf GCC (GENDEV/sh-elf/bin/sh-elf-*), as BlakeStone32X's Makefile.
GENDEV   ?= /opt/shelf
LEVEL    ?= ../../avp_work/lvl1.bin
NAME     ?= AvP_RT3
TITLE    ?= AVP CD32X RT3
LEVELOFS  = 65536
PREFIX = $(GENDEV)/bin/sh-elf-
CC = $(PREFIX)gcc
AS = $(PREFIX)as
OBJC = $(PREFIX)objcopy
INC = -Imars -Isrc
CFLAGS = -c -std=c11 -m2 -mb -Wall -Wextra -Wno-unused-parameter -D__32X__ -DMARS \
         -fomit-frame-pointer -fno-common -ffunction-sections -fdata-sections -fno-builtin -ffreestanding $(INC)
LDFLAGS = -T mars/mars-ssf.ld -Wl,-Map=build/output.map -nostdlib -Wl,--gc-sections
LIBS = -lgcc
OBJS = build/crt0.o build/main.o build/render.o build/tables.o build/font.o build/marshw.o build/sh2_fixed.o \
       build/r_asm.o build/libc.o
all: build/$(NAME).32x
build:
	mkdir -p build
mars/src-md/rt_md.bin: mars/src-md/rt_md.s | build
	m68k-linux-gnu-as -m68000 --register-prefix-optional -o build/rt_md.o $<
	m68k-linux-gnu-ld -Ttext 0x880800 -e _start -o build/rt_md.elf build/rt_md.o
	m68k-linux-gnu-objcopy -O binary build/rt_md.elf $@
build/crt0.o: mars/crt0.s mars/src-md/rt_md.bin | build
	$(AS) --big --isa=sh2 -Imars $< -o $@
build/%.o: src/%.s | build
	$(AS) --big --isa=sh2 $< -o $@
build/sh2_fixed.o: mars/sh2_fixed.s | build
	$(AS) --big --isa=sh2 $< -o $@
build/marshw.o: mars/marshw.c | build
	$(CC) $(CFLAGS) -O1 $< -o $@
build/%.o: src/%.c src/render.h | build
	$(CC) $(CFLAGS) -O2 $< -o $@
build/code.elf: $(OBJS)
	$(CC) $(LDFLAGS) $(OBJS) $(LIBS) -o $@
build/romheaderfix: src/romheaderfix.c | build
	gcc -O2 -o $@ $<
build/$(NAME).32x: build/code.elf build/romheaderfix $(LEVEL)
	$(OBJC) -O binary build/code.elf build/code.bin
	python3 mkrom.py build/code.bin $(LEVEL) $(LEVELOFS) $@
	build/romheaderfix "SEGA 32X" "$(TITLE)" $@
clean:
	rm -rf build
