/* text.h - 8x8 text into the 32X frame buffer (packed pixels, 320 wide), for menus and messages. */
#ifndef TEXT_H
#define TEXT_H
#include <stdint.h>
uint8_t *screen_pixels(void);                  /* the frame buffer being drawn (after the 32X's line table) */
void text_colours(uint8_t fg, uint8_t bg);     /* palette indices */
void text_put(int col, int row, const char *s);  /* 40 columns x 28 rows */
void text_clear(void);                         /* the frame buffer being drawn, in the background colour */
void text_message(const char *s);              /* both frame buffers: one line in the middle */
char *text_str(char *p, const char *s);        /* small helpers for building lines */
char *text_uint(char *p, unsigned v);
#endif
