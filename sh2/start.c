/* start.c - after the 32X start code (sh2/crt0.s): the hardware set up, then the game (game/game.h). */
#include "32x.h"
#include "marshw.h"
#include "cart.h"
#include "../game/game.h"

int main(void)
{
	Mars_Init();
	Mars_InitVideo(224);
	SH2_WDT_WTCSR_TCNT = 0x5A00;
	SH2_WDT_WTCSR_TCNT = 0xA53E;   /* the watchdog timer counts SH2 clock / 4096: Mars_GetWDTCount (as D32XR) */
	game_main();
	for (;;) ;
	return 0;
}

/* the slave SH2: from SDRAM, so that it never runs cart code while the 68000 holds the cart (cart.h) */
void RAMCODE secondary(void)
{
	game_secondary();
	for (;;) ;
}
