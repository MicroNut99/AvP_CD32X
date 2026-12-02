/* AvP CD32X renderer test (RT1) - the first Marine level of the Jaguar game, drawn by both SH2s, timed.
   The camera turns on its own through four places of the level (two halls, two corridors);
   the d-pad takes over.  A = floors/ceilings on/off   B = view size   C = floor detail full/half
   START = 2 CPUs / 1 CPU.  On screen: pictures a second, and the master's time for walls and floors.
   Built on BlakeStone32X's speed test (MicroNut99/BlakeStone32X src/main.c) and D32XR's 32X code. */
#include <string.h>
#include "marshw.h"
#include "render.h"

#define VERSION   "RT1"
#define LEVEL_ADDR 0x02040000      /* cart offset 0x40000, set by the build */
#define FBW       320

#define CMD_NONE   0
#define CMD_RENDER 1
#define CMD_PING   2

extern const uint8_t font8x8[];
extern void CacheControl(int mode);

static uint8_t maze_ram[MAPW * MAPW * 8];
static uint8_t light_ram[NLIGHT * 256] __attribute__((aligned(16)));
static uint8_t flat_ram[3 * 32768] __attribute__((aligned(16)));
static uint8_t pal[768];

static view_t view;
static view_t shared_view __attribute__((aligned(16)));
static rwork_t work_pri, work_sec;

#define UNCACHED(p) ((void *)(((uintptr_t)(p)) | 0x20000000))

static uint8_t white, black;

static void put_text(uint8_t *fb, int x, int y, const char *s)
{
	uint16_t pair[4];
	pair[0] = (uint16_t)(black * 0x0101);
	pair[1] = (uint16_t)((black << 8) | white);
	pair[2] = (uint16_t)((white << 8) | black);
	pair[3] = (uint16_t)(white * 0x0101);
	for (; *s; s++, x += 8) {
		int c = (unsigned char)*s, r;
		const uint8_t *g;
		uint16_t *d;
		if (c >= 'a' && c <= 'z') c -= 32;
		if (c < 0x20 || c > 0x7F) c = '?';
		g = font8x8 + (c - 0x20) * 8;
		if (x > FBW - 8) return;
		d = (uint16_t *)(fb + y * FBW + x);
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

static char *utoa_(char *p, unsigned v)
{
	char t[12]; int n = 0;
	do { t[n++] = '0' + v % 10; v /= 10; } while (v);
	while (n) *p++ = t[--n];
	*p = 0;
	return p;
}
static char *str_(char *p, const char *s) { while (*s) *p++ = *s++; *p = 0; return p; }
static char *dec1_(char *p, unsigned v10) { p = utoa_(p, v10 / 10); p = str_(p, "."); return utoa_(p, v10 % 10); }

static uint8_t *fbpix(void) { return (uint8_t *)(&MARS_FRAMEBUFFER + 0x100); }

static void clear_fb(void)
{
	uint32_t *p = (uint32_t *)fbpix();
	int n = FBW * 224 / 4;
	uint32_t c = black * 0x01010101u;
	while (n--) *p++ = c;
}

static void message(const char *s)
{
	int pass;
	for (pass = 0; pass < 2; pass++) { clear_fb(); put_text(fbpix(), 8, 100, s); Mars_FlipFrameBuffers(1); }
}

static void stop(const char *s) { message(s); for (;;) ; }

void secondary(void)
{
	volatile uint16_t *comm4 = (volatile uint16_t *)&MARS_SYS_COMM4;
	for (;;) {
		int cmd;
		while ((cmd = *comm4) != CMD_RENDER && cmd != CMD_PING) ;
		CacheControl(0x11);
		if (cmd == CMD_RENDER) {
			const view_t *v = (const view_t *)UNCACHED(&shared_view);
			view_t lv = *v;
			R_Render(&lv, lv.cols / 2, lv.cols, (rwork_t *)&work_sec);
		}
		*comm4 = CMD_NONE;
	}
}

/* the camera: four places of level 1 (cells): a hall, two corridors, a hall; a full turn at each */
static const int32_t spots[4][2] = { {0x158000, 0x1E8000}, {0x108000, 0x238000}, {0x068000, 0x128000}, {0x228000, 0x268000} };

static int32_t ppx, ppy;
static int pang;

static void move_player(int buttons, int ticks)
{
	int32_t dx = 0, dy = 0, sp;
	if (ticks > 8) ticks = 8;
	if (buttons & SEGA_CTRL_LEFT)  pang = (pang + 6 * ticks) & 1023;
	if (buttons & SEGA_CTRL_RIGHT) pang = (pang - 6 * ticks) & 1023;
	sp = 0x1400 * ticks;
	if (buttons & SEGA_CTRL_UP)   { dx += R_FixedMul(R_COS(pang), sp); dy -= R_FixedMul(R_SIN(pang), sp); }
	if (buttons & SEGA_CTRL_DOWN) { dx -= R_FixedMul(R_COS(pang), sp); dy += R_FixedMul(R_SIN(pang), sp); }
	ppx += dx; ppy += dy;
}

static const short sizes[][2] = { {320, 224}, {320, 192}, {288, 176}, {256, 160}, {224, 144} };
#define NUMSIZES 5

int main(void)
{
	char b[64], *p;
	int i, sizeidx = 0, lowplanes = 0, floors = 1, twocpu = 1, manual = 0, spot = 0, turned = 0;
	int prev = 0xFFFF, frames = 0, fps10 = 0;
	unsigned draw_sum = 0, mdraw_sum = 0, draw10 = 0, mdraw10 = 0;
	unsigned wall_sum = 0, plane_sum = 0, wall10 = 0, plane10 = 0;
	unsigned t_last, t_window;
	const uint8_t *level = (const uint8_t *)LEVEL_ADDR;

	Mars_Init();
	Mars_InitVideo(224);
	SH2_WDT_WTCSR_TCNT = 0x5A00;
	SH2_WDT_WTCSR_TCNT = 0xA53E;   /* WDT: SH2 clock / 4096 (as D32XR) */

	for (i = 0; i < 256; i++) {    /* the level's 32X colours (BGR555) as the 8-bit RGB Mars_SetPalette takes */
		unsigned c = (level[0x210 + i * 2] << 8) | level[0x211 + i * 2];
		pal[i * 3] = (uint8_t)((c & 31) << 3); pal[i * 3 + 1] = (uint8_t)((c >> 5 & 31) << 3);
		pal[i * 3 + 2] = (uint8_t)((c >> 10 & 31) << 3);
	}
	black = 0; white = 0;
	for (i = 1; i < 256; i++)
		if (pal[i * 3] + pal[i * 3 + 1] + pal[i * 3 + 2] > pal[white * 3] + pal[white * 3 + 1] + pal[white * 3 + 2]) white = (uint8_t)i;
	Mars_SetPalette(pal);
	Mars_WaitTicks(2);

	i = R_Init(level, maze_ram, light_ram, flat_ram, sizeof flat_ram);
	if (i < 0) stop("RT1: NO LEVEL DATA AT 0x40000");

	MARS_SYS_COMM4 = CMD_PING;
	t_last = mars_vblank_count;
	while (MARS_SYS_COMM4 != CMD_NONE && mars_vblank_count - t_last < 120) ;
	if (MARS_SYS_COMM4 != CMD_NONE) stop("RT1: SLAVE SH2 DID NOT ANSWER");

	work_pri.timer = Mars_GetWDTCount;
	work_sec.timer = 0;
	ppx = spots[0][0]; ppy = spots[0][1]; pang = 0;

	memset(&view, 0, sizeof(view));
	view.pitch = FBW;
	{
		int redo = 2;
		t_last = t_window = mars_vblank_count;
		for (;;) {
			int bt, pressed, ticks, w, h;
			unsigned now;

			w = sizes[sizeidx][0]; h = sizes[sizeidx][1];
			if (redo) {
				R_SetupView(&view, w, h, lowplanes);
				view.fb = fbpix() + ((224 - h) / 2) * FBW + (FBW - w) / 2;
				clear_fb();
				redo--;
			}
			view.floors = floors;

			bt = Mars_ReadController(0);
			if (bt < 0) bt = 0;
			pressed = bt & ~prev;
			prev = bt;
			if (pressed & SEGA_CTRL_A) floors ^= 1;
			if (pressed & SEGA_CTRL_B) { sizeidx = (sizeidx + 1) % NUMSIZES; redo = 2; }
			if (pressed & SEGA_CTRL_C) { lowplanes ^= 1; redo = 2; }
			if (pressed & SEGA_CTRL_START) twocpu ^= 1;
			if (bt & (SEGA_CTRL_LEFT | SEGA_CTRL_RIGHT | SEGA_CTRL_UP | SEGA_CTRL_DOWN)) manual = 1;

			now = mars_vblank_count;
			ticks = now - t_last;
			t_last = now;
			if (manual) move_player(bt, ticks ? ticks : 1);
			else {   /* a turn of 1024 in 256 pictures, then the next place */
				pang = (pang + 4) & 1023;
				if ((turned += 4) >= 1024) { turned = 0; spot = (spot + 1) & 3; ppx = spots[spot][0]; ppy = spots[spot][1]; }
			}
			R_SetCamera(&view, ppx, ppy, pang);

			{
				int t0 = Mars_GetWDTCount(), t1, t2;
				if (twocpu) {
					memcpy(UNCACHED(&shared_view), &view, sizeof(view));
					MARS_SYS_COMM4 = CMD_RENDER;
					R_Render(&view, 0, view.cols / 2, &work_pri);
					t1 = Mars_GetWDTCount();
					while (MARS_SYS_COMM4 != CMD_NONE) ;
				} else {
					R_Render(&view, 0, view.cols, &work_pri);
					t1 = Mars_GetWDTCount();
				}
				t2 = Mars_GetWDTCount();
				draw_sum += t2 - t0;
				mdraw_sum += t1 - t0;
				wall_sum += work_pri.t_walls;
				plane_sum += work_pri.t_planes;
			}

			frames++;
			now = mars_vblank_count;
			if (now - t_window >= 60) {
				fps10 = frames * 600 / (now - t_window);
				/* WDT counts to tenths of ms: 4096 / 23.01136 MHz = 0.178 ms */
				draw10 = draw_sum * 178 / 100 / frames;
				mdraw10 = mdraw_sum * 178 / 100 / frames;
				wall10 = wall_sum * 178 / 100 / frames;
				plane10 = plane_sum * 178 / 100 / frames;
				draw_sum = mdraw_sum = wall_sum = plane_sum = 0;
				frames = 0;
				t_window = now;
			}

			p = str_(b, VERSION " FPS "); p = dec1_(p, fps10);
			p = str_(p, " DRAW "); p = dec1_(p, draw10); p = str_(p, "MS ");
			put_text(fbpix(), 0, 0, b);
			p = str_(b, "W "); p = dec1_(p, wall10); p = str_(p, " F "); p = dec1_(p, plane10);
			p = str_(p, " M "); p = dec1_(p, mdraw10);
			p = str_(p, twocpu ? " 2CPU" : " 1CPU"); p = str_(p, floors ? "" : " NOFLR"); p = str_(p, lowplanes ? " HALF" : "");
			p = str_(p, " "); p = utoa_(p, w); p = str_(p, "X"); p = utoa_(p, h); p = str_(p, " ");
			put_text(fbpix(), 0, 8, b);
			Mars_FlipFrameBuffers(1);
		}
	}
	return 0;
}
