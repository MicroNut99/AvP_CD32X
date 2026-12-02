/* PC check of the renderer: one picture with the same render.c, written as a PPM.
   hosttest <level.bin> <out.ppm> <x 16.16 hex> <y 16.16 hex> <angle 0-1023> [floors 1] [lowplanes 0] */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../src/render.h"

static uint8_t maze[32768], light[NLIGHT * 256], flats[6 * 32768], fb[320 * 224];
static rwork_t w0, w1;

int main(int argc, char **argv)
{
	FILE *f = fopen(argv[1], "rb");
	long n; uint8_t *lv; int i, r;
	view_t v;
	if (argc < 6 || !f) { fprintf(stderr, "hosttest level.bin out.ppm x y angle [floors] [lowplanes]\n"); return 1; }
	fseek(f, 0, SEEK_END); n = ftell(f); fseek(f, 0, SEEK_SET);
	lv = malloc(n); if (fread(lv, 1, n, f) != (size_t)n) return 1; fclose(f);
	r = R_Init(lv, maze, light, flats, sizeof flats);
	printf("R_Init %d\n", r);
	if (r < 0) return 1;
	memset(&v, 0, sizeof v);
	v.pitch = 320; v.floors = argc > 6 ? atoi(argv[6]) : 1;
	v.fb = fb;
	R_SetupView(&v, 320, 224, argc > 7 ? atoi(argv[7]) : 0);
	R_SetCamera(&v, (int32_t)strtol(argv[3], 0, 16), (int32_t)strtol(argv[4], 0, 16), atoi(argv[5]));
	R_Render(&v, 0, 160, &w0);
	R_Render(&v, 160, 320, &w1);
	f = fopen(argv[2], "wb");
	fprintf(f, "P6 320 224 255\n");
	for (i = 0; i < 320 * 224; i++) {
		unsigned c = (lv[0x210 + fb[i] * 2] << 8) | lv[0x211 + fb[i] * 2];
		unsigned char rgb[3] = { (c & 31) << 3, (c >> 5 & 31) << 3, (c >> 10 & 31) << 3 };
		fwrite(rgb, 1, 3, f);
	}
	fclose(f);
	return 0;
}
