/* AvP CD32X renderer test - the Jaguar AvP maze, drawn the 32X way.

   The geometry follows the Jaguar's (the PC port's software_renderer.c / maze2_column.c / projection.cpp, read
   2 Dec 2026): a 64 x 64 grid of 128-unit rooms, each cell holding its own four wall codes; a 320-column view with
   the image plane 160 pixels away; a wall column ceil(128 / distance) lines tall (scaled 224/228 here), centred;
   floor and ceiling at distance 64 / (lines from the horizon); nothing past 8 rooms (MAZE1's Z_MAX). Shading is
   MAZE1's: the wall's intensity drops 6 a room, a floor's 16 a room, done here as 32 palette tables 4 apart.

   Floors and ceilings: each cell names a ceiling and a floor texture (bytes 4 and 5). The level's (ceiling, floor)
   pairs are built at start as interleaved textures in RAM (BlakeStone32X's planepics: ceiling texel, floor texel),
   so a pixel pair of ceiling and floor costs one cell lookup and two loads.

   Built on BlakeStone32X's speed test renderer (MicroNut99/BlakeStone32X, src/render.c). */
#include <string.h>
#include "render.h"

#ifdef MARS
#define RAMCODE __attribute__((section(".sdata"), aligned(16), optimize("O2")))
extern int FixedMul2(int a, int b);
extern int FixedDiv(int a, int b);
#define FMUL(a, b) FixedMul2((a), (b))
#define FDIV(a, b) FixedDiv((a), (b))
extern void R_ColAsm(uint8_t *dst, int count, int32_t frac, int32_t step,
	const uint8_t *src, const uint8_t *sh, int pitch);
extern void R_SpanAsm(uint8_t *c, uint8_t *f, int n, int32_t fx, int32_t fy, int32_t sx, int32_t sy,
	const uint8_t *const *cellflat, const uint8_t *sh);
extern void R_SpanAsm2(uint8_t *c, uint8_t *f, int n, int32_t fx, int32_t fy, int32_t sx, int32_t sy,
	const uint8_t *const *cellflat, const uint8_t *sh);
#define R_BLACK ((const uint8_t *)0x02078000)   /* (cart: 32 KB of zeros at the end of bank 0, tools/build_duo.py) */
#else
#define RAMCODE
static int32_t FMUL(int32_t a, int32_t b) { return (int32_t)(((int64_t)a * b) >> 16); }
static int32_t FDIV(int32_t a, int32_t b)
{
	int64_t q;
	if (b == 0) return a < 0 ? (int32_t)0x80000000 : 0x7FFFFFFF;
	q = ((int64_t)a * 65536) / b;
	if (q > 0x7FFFFFFF) return 0x7FFFFFFF;
	if (q < -0x7FFFFFFF) return (int32_t)0x80000000;
	return (int32_t)q;
}
static void R_ColAsm(uint8_t *d, int n, int32_t frac, int32_t step,
	const uint8_t *src, const uint8_t *sh, int pitch)
{
	do {
		*d = sh[(int8_t)src[(frac >> 16) & 127]];
		d += pitch;
		frac += step;
	} while (--n);
}
static void R_SpanAsm(uint8_t *c, uint8_t *f, int n, int32_t fx, int32_t fy, int32_t sx, int32_t sy,
	const uint8_t *const *cellflat, const uint8_t *sh)
{
	do {
		uint32_t ux = (uint32_t)fx, uy = (uint32_t)fy;
		const uint8_t *pp = cellflat[((uy >> 10) & 0xFC0) | ((ux >> 16) & 63)];
		unsigned ti = (((uy >> 2) & 0x3F80) | ((ux >> 9) & 0x7F)) * 2;
		*c++ = sh[(int8_t)pp[ti]];
		*f++ = sh[(int8_t)pp[ti + 1]];
		fx += sx; fy += sy;
	} while (--n);
}
static void R_SpanAsm2(uint8_t *c, uint8_t *f, int n, int32_t fx, int32_t fy, int32_t sx, int32_t sy,
	const uint8_t *const *cellflat, const uint8_t *sh)
{
	do {
		R_SpanAsm(c, f, 1, fx, fy, sx, sy, cellflat, sh);
		c[1] = c[0]; f[1] = f[0]; c += 2; f += 2;
		fx += sx; fy += sy;
	} while (--n);
}
static uint8_t r_blackram[32768];
#define R_BLACK r_blackram
#endif

int32_t R_FixedMul(int32_t a, int32_t b) { return FMUL(a, b); }
int32_t R_FixedDiv(int32_t a, int32_t b) { return FDIV(a, b); }

static const uint8_t *r_maze;
static const uint8_t *r_walltex[256];          /* column-major 128 x 128, in the cart; 0 = no wall drawn */
static const uint8_t *r_light[NLIGHT];         /* middle of a table rotated by 128: index with a signed texel */
static const uint8_t *r_cellflat[MAPW * MAPW]; /* the cell's interleaved (ceiling, floor) texture */
#define r_black R_BLACK                 /* (cells with no floor or ceiling: zeros, black) */

static int32_t r_camx[MAXCOLS];
static int32_t r_rowdist[MAXROWS / 2 + 2];
static const uint8_t *r_rowlight[MAXROWS / 2 + 2];
static int32_t r_halff;                         /* wall half height x distance, 16.16 */

static uint16_t be16(const uint8_t *p) { return (uint16_t)((p[0] << 8) | p[1]); }

const uint8_t *R_Maze(void) { return r_maze; }

/* level: tools/mklevel.py's file. Returns <0 on an error, else the RAM used for floors. */
int R_Init(const uint8_t *level, uint8_t *maze_ram, uint8_t *light_ram, uint8_t *flat_ram, int flat_ram_size)
{
	int i, k, ntex, npair = 0;
	const uint8_t *tex;
	uint16_t pairkey[16];
	const uint8_t *pairptr[16];

	if (level[0] != 'A' || level[1] != 'V' || level[2] != 'P' || level[3] != 'L') return -1;
	if (be16(level + 4) != MAPW || be16(level + 6) != MAPW) return -2;
	ntex = be16(level + 8);
	tex = level + LV_MAZE + MAPW * MAPW * 8;
	memcpy(maze_ram, level + LV_MAZE, MAPW * MAPW * 8);
	r_maze = maze_ram;
	for (i = 0; i < NLIGHT; i++) {
		for (k = 0; k < 256; k++)
			light_ram[i * 256 + k] = level[LV_LIGHT + i * 256 + ((k - 128) & 255)];
		r_light[i] = light_ram + i * 256 + 128;
	}
	for (i = 0; i < 256; i++) {
		int t = level[LV_WALLTEX + i];
		r_walltex[i] = t < ntex ? tex + t * 16384 : 0;
	}
	/* the (ceiling, floor) pairs the cells use, each an interleaved 32 KB texture */
	for (i = 0; i < MAPW * MAPW; i++) {
		const uint8_t *c = maze_ram + i * 8;
		uint16_t key = (uint16_t)((c[4] << 8) | c[5]);
		int ct = level[LV_FLATTEX + c[4]], ft = level[LV_FLATTEX + c[5]];
		if (!c[4] && !c[5]) { r_cellflat[i] = r_black; continue; }
		for (k = 0; k < npair; k++) if (pairkey[k] == key) break;
		if (k == npair) {
			uint8_t *p = flat_ram + npair * 32768;
			int j;
			if (npair == 16 || (npair + 1) * 32768 > flat_ram_size) {   /* out of room: share the first pair */
				r_cellflat[i] = npair ? pairptr[0] : r_black;
				continue;
			}
			for (j = 0; j < 16384; j++) {
				p[j * 2] = c[4] && ct < ntex ? tex[ct * 16384 + j] : 0;
				p[j * 2 + 1] = c[5] && ft < ntex ? tex[ft * 16384 + j] : 0;
			}
			pairkey[npair] = key; pairptr[npair] = p; npair++;
		}
		r_cellflat[i] = pairptr[k];
	}
	return npair * 32768;
}

void R_SetupView(view_t *v, int pixw, int rows, int lowplanes)
{
	int x, k, half = rows / 2;
	v->cols = pixw;
	v->rows = rows;
	v->lowplanes = lowplanes;
	/* image plane at half the width (Jaguar: 160 for 320 columns): plane length 1.0 */
	for (x = 0; x < pixw; x++)
		r_camx[x] = (int32_t)((((int64_t)(2 * x + 1 - pixw)) << 16) / pixw);
	/* wall half height at distance 1 room: 64 lines of the Jaguar's 228, scaled to these rows */
	r_halff = (int32_t)(((int64_t)64 * rows << 16) / 228);
	for (k = 1; k <= half + 1; k++) {
		int32_t d = (int32_t)(((int64_t)r_halff << 16) / ((k << 16) - 0x8000));
		int l = (int)((((int64_t)d) * 4) >> 16);       /* floor: intensity 16 a room = 4 tables */
		r_rowdist[k] = d;
		r_rowlight[k] = r_light[l > NLIGHT - 1 ? NLIGHT - 1 : l];
	}
	r_rowdist[0] = r_rowdist[1];
	r_rowlight[0] = r_rowlight[1];
}

void R_SetCamera(view_t *v, int32_t px, int32_t py, int ang)
{
	v->px = px;
	v->py = py;
	v->dirx = R_COS(ang);
	v->diry = -R_SIN(ang);
	v->planex = -v->diry;
	v->planey = v->dirx;
}

/* one row of ceiling (above the horizon) and floor (below), columns xa..xb */
static void RAMCODE R_Span(const view_t *v, int k, int xa, int xb, int32_t psx, int32_t psy)
{
	const int half = v->rows >> 1;
	int n = xb - xa + 1;
	int32_t d, cx, fx, fy, sx, sy;
	const uint8_t *sh;
	uint8_t *c, *f;

	if (n <= 0) return;
	c = v->fb + (half - k) * v->pitch + xa;
	f = v->fb + (half + k - 1) * v->pitch + xa;
	d = r_rowdist[k];
	if (!v->floors || d > (MAXDEPTH << 16)) {
		do { *c++ = 0; *f++ = 0; } while (--n);
		return;
	}
	cx = r_camx[xa];
	fx = v->px + FMUL(d, v->dirx + FMUL(v->planex, cx));
	fy = v->py + FMUL(d, v->diry + FMUL(v->planey, cx));
	sx = FMUL(d, psx);
	sy = FMUL(d, psy);
	sh = r_rowlight[k];
	if (v->lowplanes) {   /* one texel per two pixels, written as 16-bit words */
		if ((uintptr_t)c & 1) {
			R_SpanAsm(c, f, 1, fx, fy, sx, sy, r_cellflat, sh);
			c++; f++; fx += sx; fy += sy; n--;
		}
		if (n > 1) {
			int m = n >> 1;
			R_SpanAsm2(c, f, m, fx, fy, sx << 1, sy << 1, r_cellflat, sh);
			c += 2 * m; f += 2 * m; fx += (sx << 1) * m; fy += (sy << 1) * m; n &= 1;
		}
		if (n) R_SpanAsm(c, f, 1, fx, fy, sx, sy, r_cellflat, sh);
		return;
	}
	R_SpanAsm(c, f, n, fx, fy, sx, sy, r_cellflat, sh);
}

void RAMCODE R_Render(const view_t *v, int x0, int x1, rwork_t *w)
{
	const int rows = v->rows, half = rows >> 1, pitch = v->pitch;
	const int32_t px = v->px, py = v->py;
	const uint8_t *mz = r_maze;
	int x, k, last, t0 = 0, t1 = 0;
	int32_t psx, psy;

	if (w->timer) t0 = w->timer();

	for (x = x0; x < x1; x++) {
		int32_t cx = r_camx[x];
		int32_t rdx = v->dirx + FMUL(v->planex, cx);
		int32_t rdy = v->diry + FMUL(v->planey, cx);
		int mapx = px >> 16, mapy = py >> 16;
		int32_t adx = rdx < 0 ? -rdx : rdx, ady = rdy < 0 ? -rdy : rdy;
		int32_t ddx = adx < 0x100 ? 0x1000000 : FDIV(0x10000, adx);
		int32_t ddy = ady < 0x100 ? 0x1000000 : FDIV(0x10000, ady);
		int32_t sdx, sdy, perp, hfix, step, frac, wx;
		int stepx, stepy, side, h, y0, y1, n, tx, wall = 0, l;
		const uint8_t *src;

		if (ddx > 0x1000000) ddx = 0x1000000;
		if (ddy > 0x1000000) ddy = 0x1000000;
		if (rdx < 0) { stepx = -1; sdx = FMUL(px & 0xFFFF, ddx); }
		else         { stepx = 1;  sdx = FMUL(0x10000 - (px & 0xFFFF), ddx); }
		if (rdy < 0) { stepy = -1; sdy = FMUL(py & 0xFFFF, ddy); }
		else         { stepy = 1;  sdy = FMUL(0x10000 - (py & 0xFFFF), ddy); }

		/* walk the grid. A wall is kept once, as the left (byte 0) or top (byte 1) wall of the cell to its right or
		   below (the retail mazes leave bytes 2 and 3 empty): leaving a cell to the left or up reads its own byte,
		   to the right or down the next cell's. */
		for (;;) {
			if (sdx < sdy) {
				if (sdx > (MAXDEPTH << 16)) { wall = -1; break; }
				if (stepx < 0) wall = mz[(((mapy & 63) << 6) + (mapx & 63)) * 8];
				sdx += ddx; mapx += stepx; side = 0;
				if (stepx > 0) wall = mz[(((mapy & 63) << 6) + (mapx & 63)) * 8];
			} else {
				if (sdy > (MAXDEPTH << 16)) { wall = -1; break; }
				if (stepy < 0) wall = mz[(((mapy & 63) << 6) + (mapx & 63)) * 8 + 1];
				sdy += ddy; mapy += stepy; side = 1;
				if (stepy > 0) wall = mz[(((mapy & 63) << 6) + (mapx & 63)) * 8 + 1];
			}
			if (wall && r_walltex[wall]) break;
			if ((unsigned)mapx >= MAPW || (unsigned)mapy >= MAPW) { wall = -1; break; }
		}
		if (wall < 0) { w->height[x] = 0; continue; }   /* past Z_MAX: the floor/ceiling pass fills */

		if (side == 0) {
			perp = sdx - ddx;
			if (perp < 0x800) perp = 0x800;
			wx = py + FMUL(perp, rdy);
			tx = ((uint32_t)wx >> 9) & 127;
			if (rdx < 0) tx = 127 - tx;
		} else {
			perp = sdy - ddy;
			if (perp < 0x800) perp = 0x800;
			wx = px + FMUL(perp, rdx);
			tx = ((uint32_t)wx >> 9) & 127;
			if (rdy > 0) tx = 127 - tx;
		}
		if (wall & 0x80) tx = 127 - tx;

		hfix = FDIV(r_halff, perp);
		h = hfix >> 16;
		w->height[x] = (int16_t)(h > half ? half : h);
		if (h <= 0) continue;

		src = r_walltex[wall] + (tx << 7);
		l = (int)(((int64_t)perp * 6 / 4) >> 16);             /* wall: intensity 6 a room */
		step = FDIV(64 << 16, hfix);
		y0 = half - h; if (y0 < 0) y0 = 0;
		y1 = half + h; if (y1 > rows) y1 = rows;
		n = y1 - y0;
		frac = (64 << 16) + (y0 - half) * step + (step >> 1);
		if (frac < 0) frac = 0;
		R_ColAsm(v->fb + y0 * pitch + x, n, frac, step, src, r_light[l > NLIGHT - 1 ? NLIGHT - 1 : l], pitch);
	}

	if (w->timer) t1 = w->timer();

	/* floor/ceiling rows where the walls leave them open (BlakeStone32X / Blake's DrawPlanes) */
	psx = FMUL(v->planex, r_camx[1] - r_camx[0]);
	psy = FMUL(v->planey, r_camx[1] - r_camx[0]);
	last = half;
	for (x = x0; x < x1; x++) {
		int h = w->height[x];
		if (h > last) {
			for (k = last + 1; k <= h; k++)
				R_Span(v, k, w->spanstart[k], x - 1, psx, psy);
		} else if (h < last) {
			for (k = h + 1; k <= last; k++)
				w->spanstart[k] = (int16_t)x;
		}
		last = h;
	}
	for (k = last + 1; k <= half; k++)
		R_Span(v, k, w->spanstart[k], x1 - 1, psx, psy);

	if (w->timer) {
		int t2 = w->timer();
		w->t_walls = t1 - t0;
		w->t_planes = t2 - t1;
	}
}
