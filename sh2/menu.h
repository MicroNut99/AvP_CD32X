/* menu.h - the pause menu (Metal Slug CD32X's, m3main.c pause_menu): START opens it in the game.
   UP / DOWN pick, LEFT / RIGHT change, A or START does it, B goes back. RESUME is always first;
   "MENU BY MICRONUT99" at the bottom. The game gives the items. */
#ifndef MENU_H
#define MENU_H

typedef struct {
	const char *label;            /* up to 13 characters */
	int *value;                   /* a choice: 0..count-1, changed by LEFT / RIGHT (and A) */
	int count;                    /* 0: an action - A or START runs it */
	const char *const *names;     /* the choice's names (count of them); 0: shown as a number, value + 1 */
	const char *help;             /* the line shown while it is picked (0: none) */
	void (*action)(void);         /* an action's function (or called after a choice changes; 0: none) */
} menu_item_t;

/* runs the menu until RESUME or B; returns 1 if any choice changed (save the settings then) */
int menu_run(const char *title, const menu_item_t *items, int n);

#endif
