/* cart.h - the template's SH2 library: the 14 MB cart, MD+ music, the SD-card save, the pad, the palette.
   The 68000 side is md/md_main.s; the protocol is in docs/01_TEMPLATE.md. */
#ifndef CART_H
#define CART_H
#include <stdint.h>

/* ---- the cart: 28 banks of 512 KB (banks 0-27 = 14 MB, the EverDrive PRO's pages 0-6). The SH2s see 8
   windows of 512 KB at 0x02000000; window 0 is always bank 0 (the program). The EverDrive starts the ROM with
   bank n in window n. */
#define CART_WINDOW(w)   ((const uint8_t *)(0x02000000 + (w) * 0x80000))
void cart_map(int window, int bank);           /* window 1-7 = bank 0-27 (the 68000 writes the register) */
int  cart_bank(int window);                    /* the bank in that window now */

/* ---- MD+ music (the EverDrive plays <ROM name>.cue's audio tracks from the SD card) */
int  mdp_play(int track, int repeat);          /* 1: sent; 0: no MD+ (no .cue beside the ROM, or not a PRO) */
int  mdp_stop(void);

/* ---- the save: the EverDrive's bank 31 (battery RAM), kept on the SD card as
   MEGA/gamedata/<ROM name>/bram.srm. Records anywhere in its first 64 KB (even offsets):
   'SAVE', the length, a 16-bit sum, the data. A blank or bad record reads as "no save". */
int  save_read(unsigned offset, void *buf, int len);       /* 1 if a good record was there */
void save_write(unsigned offset, const void *buf, int len);
#define SAVE_SETTINGS 0xF000                   /* the pause menu's settings (sh2/menu.c); games use 0x0000- */

/* ---- the pad (pad 1, SEGA_CTRL_* of 32x.h, 1 = held), read by the 68000 every vertical blank */
int  pad_read(void);

/* ---- the palette: written to a copy (any time), copied into the 32X's palette at the start of a vertical
   blank by screen_flip(). The 32X keeps a palette write only while PEN = 1; a write as PEN goes 0 is lost
   (Sega's 32X hardware manual) - the black dots of AvP 32X. Colours are 32X words: BGR555 | 0x8000 priority. */
void pal_set(int index, uint16_t colour);
void pal_set_all(const uint16_t *colours);     /* 256 */
void pal_commit(void);                         /* now: call it only in a vertical blank */
void screen_flip(void);                        /* shows the picture drawn; then the palette, if changed */

/* ---- the 68000's commands are waited on from SDRAM: while the 68000 has RV = 1, the cart is not the SH2s'.
   The other SH2 must not run code from the cart meanwhile: give it SDRAM code (RAMCODE) or keep it waiting
   in SDRAM (sh2/start.c's secondary loop does). */
#define RAMCODE __attribute__((section(".sdata"), aligned(16), noinline))
int cart_cmd(int cmd, int arg10, int arg12);   /* returns COMM10 after the command */

#endif
