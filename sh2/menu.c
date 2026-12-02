/* menu.c - the pause menu (Metal Slug CD32X's, m3main.c pause_menu, made general). Drawn in both frame buffers
   when it opens and again only on a change (Metal Slug v53: no flash at every move). */
#include "32x.h"
#include "marshw.h"
#include "cart.h"
#include "text.h"
#include "menu.h"

#define MAXI 10

static char *pad_to(char *p, char *start, int width) { while (p - start < width) *p++ = ' '; *p = 0; return p; }

int menu_run(const char *title, const menu_item_t *items, int n)
{
	char b[48], *p;
	int sel = 0, prev = SEGA_CTRL_START, redraw = 1, first = 1, changed = 0, i, k, total;
	if (n > MAXI - 1) n = MAXI - 1;
	total = n + 1;                                  /* RESUME first */
	for (;;) {
		if (redraw) {
			for (k = 0; k < 2; k++) {
				if (first) text_clear();
				text_put((40 - (int)(text_str(b, title) - b)) / 2, 3, title);
				for (i = 0; i < total; i++) {
					p = text_str(b, sel == i ? "> " : "  ");
					if (i == 0) p = text_str(p, "RESUME");
					else {
						const menu_item_t *it = &items[i - 1];
						p = text_str(p, it->label);
						if (it->count) {
							p = pad_to(p, b, 16);
							p = text_str(p, "< ");
							if (it->names) p = text_str(p, it->names[*it->value]);
							else p = text_uint(p, (unsigned)*it->value + 1);
							p = text_str(p, " >");
						}
					}
					pad_to(p, b, 32);
					text_put(4, 6 + 2 * i, b);
				}
				p = b;
				if (sel > 0 && items[sel - 1].help) p = text_str(b, items[sel - 1].help);
				pad_to(p, b, 39);
				text_put(0, 22, b);
				text_put(4, 24, "UP/DOWN PICK  LEFT/RIGHT CHANGE");
				text_put(4, 25, "A/START: DO IT   B: BACK");
				text_put(11, 27, "MENU BY MICRONUT99");
				screen_flip();
			}
			redraw = 0; first = 0;
		} else Mars_WaitTicks(1);
		{
			int pad = pad_read(), hit = pad & ~prev, d;
			prev = pad;
			if (hit & SEGA_CTRL_UP) { sel = (sel + total - 1) % total; redraw = 1; }
			if (hit & SEGA_CTRL_DOWN) { sel = (sel + 1) % total; redraw = 1; }
			if (hit & SEGA_CTRL_B) break;
			if (sel == 0) { if (hit & (SEGA_CTRL_A | SEGA_CTRL_START)) break; continue; }
			{
				const menu_item_t *it = &items[sel - 1];
				d = (hit & SEGA_CTRL_RIGHT) ? 1 : (hit & SEGA_CTRL_LEFT) ? -1 : 0;
				if (!it->count) {
					if ((hit & (SEGA_CTRL_A | SEGA_CTRL_START)) && it->action) { it->action(); first = 1; redraw = 1; }
					continue;
				}
				if (!d && (hit & (SEGA_CTRL_A | SEGA_CTRL_START))) d = 1;
				if (d) {
					*it->value = (*it->value + it->count + d) % it->count;
					if (it->action) it->action();
					changed = 1; redraw = 1;
				}
			}
		}
	}
	while (pad_read() & (SEGA_CTRL_START | SEGA_CTRL_A | SEGA_CTRL_B)) Mars_WaitTicks(1);   /* (let go first) */
	return changed;
}
