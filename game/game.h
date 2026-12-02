/* game.h - what the template calls in the game (game/<GAME>/, Makefile GAME=). The game goes here.

   void game_main(void);       the master SH2, after the hardware is set up (sh2/start.c); never returns
   void game_secondary(void);  the slave SH2, in SDRAM (declare it RAMCODE); never returns

   What the template gives (sh2/): cart.h (banks, MD+ music, the SD-card save, the pad, the palette), text.h,
   menu.h (the pause menu), marshw.h / 32x.h (D32XR's 32X hardware library), and the 68000 program
   (md/md_main.s). docs/01_TEMPLATE.md has the rules and the memory map. */
#ifndef GAME_H
#define GAME_H
void game_main(void);
void game_secondary(void);
#endif
