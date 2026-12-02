/* game/placeholder - stands in for the game until it is put here (game/game.h). It shows the template working:
   the pause menu on START, MD+ music, a bank of the cart mapped and read, the save on the SD card.
   Its data (game/placeholder/data.txt): a line of text at the start of bank 1 and of bank 27. */
#include "32x.h"
#include "marshw.h"
#include "cart.h"
#include "text.h"
#include "menu.h"
#include "../game.h"

static const char *const onoff[] = { "OFF", "ON" };
static const char *const tracks[] = { "2", "3", "4" };
static int music = 1, track = 0;                 /* settings: kept at SAVE_SETTINGS */
static unsigned boots;                           /* a "game save": how many times this ROM has started */

static void play(void)
{
	if (music) mdp_play(track + 2, 1); else mdp_stop();     /* (track 1 is the cue's data track) */
}
static void forget(void) { boots = 0; save_write(0x0000, &boots, sizeof boots); }

static const menu_item_t items[] = {
	{ "MUSIC", &music, 2, onoff, "MD+: THE CUE'S TRACKS FROM THE SD CARD", play },
	{ "TRACK", &track, 3, tracks, "TRACK 2, 3 OR 4 OF THE CUE", play },
	{ "FORGET SAVE", 0, 0, 0, "THE START COUNT BACK TO 0", forget },
};

static void line(int row, const char *a, const char *b)
{
	char s[48], *p = text_str(s, a);
	p = text_str(p, b);
	while (p - s < 39) *p++ = ' ';
	*p = 0;
	text_put(0, row, s);
}

void game_main(void)
{
	static const uint16_t colours[4] = { 0x0000, 0x7FFF, 0x03E0 | 0x001F, 0x7C00 };   /* black, white, yellow, blue */
	char n[16];
	int i, mdp, prev = 0, frame = 0;
	struct { int music, track; } set;

	for (i = 0; i < 256; i++) pal_set(i, colours[i & 3]);
	text_colours(1, 0);
	text_message("TEMPLATE STARTING");

	if (save_read(SAVE_SETTINGS, &set, sizeof set)) { music = set.music & 1; track = set.track % 3; }
	if (!save_read(0x0000, &boots, sizeof boots)) boots = 0;
	boots++;
	save_write(0x0000, &boots, sizeof boots);
	mdp = music ? mdp_play(track + 2, 1) : mdp_stop();

	for (;;) {
		int pad = pad_read(), hit = pad & ~prev;
		prev = pad;
		if (hit & SEGA_CTRL_START) {
			if (menu_run("PAUSED", items, 3)) {
				set.music = music; set.track = track;
				save_write(SAVE_SETTINGS, &set, sizeof set);
			}
			prev = pad_read();
		}
		text_clear();
		text_put(9, 2, "AVP 14 MB MD+ TEMPLATE");
		text_put(4, 4, "YOUR GAME GOES IN GAME/ (GAME.H)");
		line(7, "MD+:          ", mdp ? "ON" : "NOT FOUND (NO .CUE?)");
		line(8, "MUSIC:        ", music ? (text_uint(text_str(n, "TRACK "), (unsigned)track + 2), n) : "OFF");
		line(10, "BANK 1:       ", (const char *)CART_WINDOW(1));
		cart_map(7, 27);
		line(11, "BANK 27:      ", (const char *)CART_WINDOW(7));
		cart_map(7, 7);
		text_uint(n, boots);
		line(13, "STARTS SAVED: ", n);
		line(14, "              ", "(BANK 31: BRAM.SRM)");
		text_uint(n, (unsigned)frame++);
		line(16, "FRAME:        ", n);
		text_put(8, 20, "START: THE PAUSE MENU");
		screen_flip();
	}
}

void RAMCODE game_secondary(void)
{
	for (;;) ;                                   /* (idle, in SDRAM) */
}
