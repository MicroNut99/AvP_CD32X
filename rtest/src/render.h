/* AvP CD32X renderer test - the Jaguar AvP maze drawn the 32X way.
   Portable C: runs on the 32X SH2s and in the PC host test (host/hosttest.c).
   Built on BlakeStone32X's speed test (MicroNut99/BlakeStone32X src/), which is built on D32XR's 32X code. */
#ifndef RENDER_H
#define RENDER_H
#include <stdint.h>

#define MAPW      64
#define MAXCOLS   320
#define MAXROWS   224
#define NLIGHT    32
#define MAXDEPTH  8            /* rooms: MAZE1's Z_MAX; past it the ray stops (black) */

/* tools/mklevel.py's level file (big-endian) */
#define LV_WALLTEX 0x0010
#define LV_FLATTEX 0x0110
#define LV_PAL     0x0210
#define LV_LIGHT   0x0410
#define LV_MAZE    0x2410

typedef struct {
	int32_t px, py;          /* 16.16 cells */
	int32_t dirx, diry;      /* 16.16 unit vector */
	int32_t planex, planey;  /* 16.16 camera plane (focal 160 px for 320 columns: plane length 1.0) */
	int cols, rows;
	int floors;
	int lowplanes;           /* floors/ceilings one texel per two pixels */
	uint8_t *fb;             /* top-left pixel of the view */
	int pitch;
} view_t;

typedef struct {
	int16_t height[MAXCOLS];
	int16_t spanstart[MAXROWS / 2 + 2];
	int (*timer)(void);
	int t_walls, t_planes;
} rwork_t;

int  R_Init(const uint8_t *level, uint8_t *maze_ram, uint8_t *light_ram, uint8_t *flat_ram, int flat_ram_size);
void R_SetupView(view_t *v, int pixw, int rows, int lowplanes);
void R_SetCamera(view_t *v, int32_t px, int32_t py, int ang);
void R_Render(const view_t *v, int x0, int x1, rwork_t *w);
const uint8_t *R_Maze(void);

int32_t R_FixedMul(int32_t a, int32_t b);
int32_t R_FixedDiv(int32_t a, int32_t b);

extern const int32_t r_sintab[1024 + 256];
#define R_SIN(a) r_sintab[(a) & 1023]
#define R_COS(a) r_sintab[((a) & 1023) + 256]

#endif
