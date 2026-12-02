/* cart.c - the template's SH2 library (cart.h). */
#include "32x.h"
#include "marshw.h"
#include "cart.h"

#define COMM(n) (*(volatile uint16_t *)(0x20004020 + (n)))
#define C_BK 0x424B
#define C_MP 0x4D50
#define C_MS 0x4D53
#define C_SR 0x5352
#define C_SW 0x5357

static int win[8] = { 0, 1, 2, 3, 4, 5, 6, 7 };

int RAMCODE cart_cmd(int cmd, int arg10, int arg12)
{
	COMM(10) = (uint16_t)arg10;
	COMM(12) = (uint16_t)arg12;
	COMM(14) = (uint16_t)cmd;
	while (COMM(14)) ;
	return COMM(10);
}

void cart_map(int window, int bank)
{
	if (window < 1 || window > 7 || bank < 0 || bank > 27) return;
	cart_cmd(C_BK, bank, window);
	win[window] = bank;
}

int cart_bank(int window) { return win[window & 7]; }

int mdp_play(int track, int repeat) { return cart_cmd(C_MP, track, repeat ? 1 : 0); }
int mdp_stop(void) { return cart_cmd(C_MS, 0, 0); }

static unsigned sread(unsigned at) { cart_cmd(C_SR, at, 0); return COMM(12); }
static void swrite(unsigned at, unsigned w) { cart_cmd(C_SW, at, w); }

int save_read(unsigned offset, void *buf, int len)
{
	uint8_t *b = buf;
	unsigned sum = 0, i, w;
	offset &= 0xFFFE;
	if (sread(offset) != 0x5341 || sread(offset + 2) != 0x5645) return 0;     /* 'SAVE' */
	if ((int)sread(offset + 4) != len) return 0;
	for (i = 0; i < (unsigned)len; i += 2) {
		w = sread(offset + 8 + i);
		b[i] = (uint8_t)(w >> 8);
		if (i + 1 < (unsigned)len) b[i + 1] = (uint8_t)w;
		sum += w;
	}
	return (sum & 0xFFFF) == sread(offset + 6);
}

void save_write(unsigned offset, const void *buf, int len)
{
	const uint8_t *b = buf;
	unsigned sum = 0, i, w;
	offset &= 0xFFFE;
	swrite(offset, 0);                           /* (the magic last: a cut write reads as no save) */
	swrite(offset + 4, (unsigned)len);
	for (i = 0; i < (unsigned)len; i += 2) {
		w = b[i] << 8 | (i + 1 < (unsigned)len ? b[i + 1] : 0);
		swrite(offset + 8 + i, w);
		sum += w;
	}
	swrite(offset + 6, sum & 0xFFFF);
	swrite(offset + 2, 0x5645);
	swrite(offset, 0x5341);
}

int pad_read(void) { return COMM(8); }

/* ---- the palette */
static uint16_t pal_copy[256];
static volatile int pal_dirty;

void pal_set(int index, uint16_t colour) { pal_copy[index & 255] = colour; pal_dirty = 1; }
void pal_set_all(const uint16_t *colours)
{
	int i;
	for (i = 0; i < 256; i++) pal_copy[i] = colours[i];
	pal_dirty = 1;
}

/* the copy into the palette, each entry read back and written again until it holds (at most 8 times) */
void pal_commit(void)
{
	volatile uint16_t *cram = (volatile uint16_t *)0x20004200;
	int i, k;
	pal_dirty = 0;
	for (i = 0; i < 256; i++) {
		uint16_t c = pal_copy[i];
		for (k = 0; k < 8 && cram[i] != c; k++) cram[i] = c;
	}
}

/* Mars_FlipFrameBuffers(1) waits until the new frame shows: that is the start of a vertical blank */
void screen_flip(void)
{
	Mars_FlipFrameBuffers(1);
	if (pal_dirty) pal_commit();
}
