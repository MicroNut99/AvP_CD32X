/* AvP CD32X renderer test (RT3) - the first Marine level of the Jaguar game, drawn by both SH2s, timed.
   The camera turns on its own through four places of the level (two halls, two corridors); the d-pad takes over.
   START: the pause menu, as Metal Slug CD32X's (m3main.c pause_menu: UP / DOWN pick, LEFT / RIGHT change,
   A or START does it, B goes back) - every setting of the test is there (RT1 had them on A / B / C / START;
   START is the pause button, the owner, 2 Dec 2026), and CORE: Tzar's AvP 32X (its MD+ build, banks 1-27 of this
   cart, tools/build_duo.py) started in place of the test. The settings are kept in the EverDrive's bank 31 (on the
   SD card) by the 68000 (mars/src-md/rt_md.s). On screen: pictures a second, the frame's draw time, and the
   master's time for walls (W) and floors (F).
   Built on BlakeStone32X's speed test (MicroNut99/BlakeStone32X src/main.c) and D32XR's 32X code. */
#include <string.h>
#include "marshw.h"
#include "render.h"

#define VERSION   "RT3"
#define LEVEL_ADDR 0x02010000      /* cart offset 0x10000, set by the build (all of the test in bank 0) */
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

/* the 68000 (rt_md.s): the pad in COMM8; commands in COMM14, waited on from SDRAM - while the 68000 holds the
   cart (RV = 1) the SH2s must not read it */
static int rt_pad(void) { return *(volatile uint16_t *)&MARS_SYS_COMM8; }
static int __attribute__((section(".sdata"), aligned(16), noinline)) rt_cmd(int cmd)
{
	volatile uint16_t *c14 = (volatile uint16_t *)((uintptr_t)&MARS_SYS_COMM14 | 0x20000000);
	int r;
	*c14 = (uint16_t)cmd;
	while ((r = *c14) == cmd) ;
	return r;
}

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

void __attribute__((section(".sdata"), aligned(16))) secondary(void)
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

/* the test's settings: the pause menu changes them */
static int sizeidx, lowplanes, floors = 1, twocpu = 1, manual, spot, turned;

/* the settings in bank 31 (rt_md.s 'LD' / 'SV'): COMM10 = size | half << 4 | floors << 5 | cpus << 6 | d-pad << 7 |
   place << 8, COMM12 = 3 (this layout) */
static int settings_word(void)
{
	return sizeidx | lowplanes << 4 | floors << 5 | twocpu << 6 | manual << 7 | spot << 8;
}
static void settings_load(void)
{
	if (rt_cmd(0x4C44) != 0x4F4B || MARS_SYS_COMM12 != 3) return;     /* 'LD' -> 'OK' */
	{
		int w = MARS_SYS_COMM10;
		sizeidx = (w & 15) < NUMSIZES ? (w & 15) : 0;
		lowplanes = w >> 4 & 1; floors = w >> 5 & 1; twocpu = w >> 6 & 1; manual = w >> 7 & 1;
		spot = w >> 8 & 3;
	}
}
static void settings_save(void)
{
	MARS_SYS_COMM10 = (uint16_t)settings_word();
	MARS_SYS_COMM12 = 3;
	rt_cmd(0x5356);                                                     /* 'SV' */
}

static void place(int k) { spot = k & 3; turned = 0; ppx = spots[spot][0]; ppy = spots[spot][1]; }

static char *pad_(char *p, char *start, int width) { while (p - start < width) *p++ = ' '; *p = 0; return p; }

/* the pause menu (Metal Slug CD32X's, m3main.c): drawn in both buffers when it opens, and again only on a change */
static void pause_menu(void)
{
	enum { NITEM = 8 };
	int core = 0, before = settings_word();
	char b[48], *p;
	int sel = 0, prev = SEGA_CTRL_START, redraw = 1, first = 1, i, k;
	for (;;) {
		if (redraw) {
			for (k = 0; k < 2; k++) {
				uint8_t *fb = fbpix();
				if (first) clear_fb();
				put_text(fb, 8 * 7, 8 * 3, "AVP CD32X " VERSION " - PAUSED");
				for (i = 0; i < NITEM; i++) {
					p = str_(b, sel == i ? "> " : "  ");
					if (i == 0) p = str_(p, "RESUME");
					else if (i == 1) { p = str_(p, "VIEW SIZE    < "); p = utoa_(p, sizes[sizeidx][0]); p = str_(p, "X"); p = utoa_(p, sizes[sizeidx][1]); p = str_(p, " >"); }
					else if (i == 2) { p = str_(p, "FLOORS       < "); p = str_(p, floors ? "ON" : "OFF"); p = str_(p, " >"); }
					else if (i == 3) { p = str_(p, "FLOOR DETAIL < "); p = str_(p, lowplanes ? "HALF" : "FULL"); p = str_(p, " >"); }
					else if (i == 4) { p = str_(p, "CPUS         < "); p = str_(p, twocpu ? "2" : "1"); p = str_(p, " >"); }
					else if (i == 5) { p = str_(p, "CAMERA       < "); p = str_(p, manual ? "D-PAD" : "AUTO"); p = str_(p, " >"); }
					else if (i == 6) { p = str_(p, "PLACE        < "); p = utoa_(p, spot + 1); p = str_(p, " >"); }
					else { p = str_(p, "CORE         < "); p = str_(p, core ? "TZAR AVP 32X" : "RENDER TEST"); p = str_(p, " >"); }
					pad_(p, b, 30);
					put_text(fb, 8 * 6, 8 * (6 + 2 * i), b);
				}
				p = b;
				if (sel == 1) p = str_(b, "SMALLER VIEW: MORE PICTURES A SECOND");
				else if (sel == 3) p = str_(b, "HALF: ONE FLOOR TEXEL FOR TWO PIXELS");
				else if (sel == 4) p = str_(b, "1: THE SECOND SH2 IDLE (A TEST)");
				else if (sel == 6) p = str_(b, "WHERE THE CAMERA STANDS: 1-4");
				else if (sel == 7) p = str_(b, core ? "A: START TZAR'S GAME (POWER: BACK)" : "THIS TEST");
				pad_(p, b, 39);
				put_text(fb, 0, 8 * 22, b);
				put_text(fb, 8 * 4, 8 * 24, "UP/DOWN PICK  LEFT/RIGHT CHANGE");
				put_text(fb, 8 * 4, 8 * 25, "A/START: DO IT   B: BACK");
				put_text(fb, 8 * 11, 8 * 27, "MENU BY MICRONUT99");
				Mars_FlipFrameBuffers(1);
			}
			redraw = 0; first = 0;
		} else Mars_WaitTicks(1);
		{
			int pad = rt_pad(), hit, d;
			hit = pad & ~prev;
			prev = pad;
			if (hit & SEGA_CTRL_UP) { sel = (sel + NITEM - 1) % NITEM; redraw = 1; }
			if (hit & SEGA_CTRL_DOWN) { sel = (sel + 1) % NITEM; redraw = 1; }
			d = (hit & SEGA_CTRL_RIGHT) ? 1 : (hit & SEGA_CTRL_LEFT) ? -1 : 0;
			if ((hit & (SEGA_CTRL_A | SEGA_CTRL_START)) && sel > 0) d = 1;
			if (d) {
				if (sel == 1) sizeidx = (sizeidx + NUMSIZES + d) % NUMSIZES;
				if (sel == 2) floors ^= 1;
				if (sel == 3) lowplanes ^= 1;
				if (sel == 4) twocpu ^= 1;
				if (sel == 5) manual ^= 1;
				if (sel == 6) place(spot + 4 + d);
				if (sel == 7 && !(hit & (SEGA_CTRL_A | SEGA_CTRL_START))) core ^= 1;
				redraw = 1;
			}
			if (sel == 7 && core && (hit & (SEGA_CTRL_A | SEGA_CTRL_START))) {
				if (settings_word() != before) settings_save();
				message("STARTING TZAR'S AVP 32X");
				rt_cmd(0x545A);                 /* 'TZ': the 68000 restarts the console into banks 1-27 */
				for (;;) ;
			}
			if (hit & SEGA_CTRL_B) break;
			if ((hit & (SEGA_CTRL_A | SEGA_CTRL_START)) && sel == 0) break;
		}
	}
	while (rt_pad() & (SEGA_CTRL_START | SEGA_CTRL_A | SEGA_CTRL_B))
		Mars_WaitTicks(1);     /* (let go first) */
	if (settings_word() != before) settings_save();
}

int main(void)
{
	char b[64], *p;
	int i;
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
	if (i < 0) stop(VERSION ": NO LEVEL DATA AT 0x40000");

	MARS_SYS_COMM4 = CMD_PING;
	t_last = mars_vblank_count;
	while (MARS_SYS_COMM4 != CMD_NONE && mars_vblank_count - t_last < 120) ;
	if (MARS_SYS_COMM4 != CMD_NONE) stop(VERSION ": SLAVE SH2 DID NOT ANSWER");

	work_pri.timer = Mars_GetWDTCount;
	work_sec.timer = 0;
	settings_load();
	place(spot); pang = 0;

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

			bt = rt_pad();
			pressed = bt & ~prev;
			prev = bt;
			if (pressed & SEGA_CTRL_START) {   /* the pause menu; the camera and the clock stop under it */
				pause_menu();
				redo = 2;
				prev = 0xFFFF;
				t_last = t_window = mars_vblank_count;
				frames = 0; draw_sum = mdraw_sum = wall_sum = plane_sum = 0;
				continue;
			}
			if (bt & (SEGA_CTRL_LEFT | SEGA_CTRL_RIGHT | SEGA_CTRL_UP | SEGA_CTRL_DOWN)) manual = 1;

			now = mars_vblank_count;
			ticks = now - t_last;
			t_last = now;
			if (manual) move_player(bt, ticks ? ticks : 1);
			else {   /* a turn of 1024 in 256 pictures, then the next place */
				pang = (pang + 4) & 1023;
				if ((turned += 4) >= 1024) place(spot + 1);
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
			p = str_(p, twocpu ? "" : " 1CPU"); p = str_(p, floors ? "" : " NOFLR"); p = str_(p, lowplanes ? " HALF" : "");
			p = str_(p, " "); p = utoa_(p, w); p = str_(p, "X"); p = utoa_(p, h); p = str_(p, " ");
			put_text(fbpix(), 0, 8, b);
			Mars_FlipFrameBuffers(1);
		}
	}
	return 0;
}
