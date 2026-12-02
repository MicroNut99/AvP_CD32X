/* text.c - 8x8 text into the 32X frame buffer (from BlakeStone32X's speed test; font.c: the 8x8 font). */
#include "32x.h"
#include "marshw.h"
#include "cart.h"
#include "text.h"

#define FBW 320
extern const uint8_t font8x8[];
static uint8_t fg = 255, bg = 0;

uint8_t *screen_pixels(void) { return (uint8_t *)(&MARS_FRAMEBUFFER + 0x100); }
void text_colours(uint8_t f, uint8_t b) { fg = f; bg = b; }

void text_put(int col, int row, const char *s)
{
	uint16_t pair[4];
	int x = col * 8, y = row * 8;
	pair[0] = (uint16_t)(bg * 0x0101);
	pair[1] = (uint16_t)((bg << 8) | fg);
	pair[2] = (uint16_t)((fg << 8) | bg);
	pair[3] = (uint16_t)(fg * 0x0101);
	for (; *s; s++, x += 8) {
		int c = (unsigned char)*s, r;
		const uint8_t *g;
		uint16_t *d;
		if (c >= 'a' && c <= 'z') c -= 32;
		if (c < 0x20 || c > 0x7F) c = '?';
		g = font8x8 + (c - 0x20) * 8;
		if (x > FBW - 8 || y > 224 - 8) return;
		d = (uint16_t *)(screen_pixels() + y * FBW + x);
		for (r = 0; r < 8; r++) {
			unsigned gr = g[r];
			d[0] = pair[(gr >> 6) & 3];
			d[1] = pair[(gr >> 4) & 3];
			d[2] = pair[(gr >> 2) & 3];
			d[3] = pair[gr & 3];
			d += FBW / 2;
		}
	}
}

void text_clear(void)
{
	uint32_t *p = (uint32_t *)screen_pixels();
	uint32_t c = bg * 0x01010101u;
	int n = FBW * 224 / 4;
	while (n--) *p++ = c;
}

void text_message(const char *s)
{
	int k, n = 0;
	while (s[n]) n++;
	for (k = 0; k < 2; k++) { text_clear(); text_put((40 - n) / 2, 13, s); screen_flip(); }
}

char *text_str(char *p, const char *s) { while (*s) *p++ = *s++; *p = 0; return p; }
char *text_uint(char *p, unsigned v)
{
	char t[12]; int n = 0;
	do { t[n++] = (char)('0' + v % 10); v /= 10; } while (v);
	while (n) *p++ = t[--n];
	*p = 0;
	return p;
}
