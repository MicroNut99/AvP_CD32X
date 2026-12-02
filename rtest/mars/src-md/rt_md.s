| rt_md.s - the renderer test's 68000 program (in place of D32XR's m68k.bin): at cart 0x800, run at 0x880800 after
| the standard 32X start code (mars/crt0.s). It does only what the test needs:
|   - both SH2s released (COMM0 'M_OK', COMM4 'S_OK' cleared);
|   - the pad read at every vertical blank (the 32X's VBLK) into COMM8 (marshw.h's SEGA_CTRL_* bits);
|   - D32XR's commands in COMM0 answered at once (Mars_Init sends two: the CD probe 0x06xx gets COMM2 = 0);
|   - the test's commands in COMM14 (the master SH2 waits on them from SDRAM - RAMCODE - since the cart leaves
|     the SH2s while RV = 1):
|       'LD' the settings from bank 31 + 0x10000 into COMM10 / COMM12; COMM14 = 'OK', or 'NO' (no save / bad sum)
|       'SV' COMM10 / COMM12 into bank 31 + 0x10000: 'AVPR', the 4 bytes, their sum; COMM14 = 0
|       'TZ' Tzar's core: banks 1-27 hold his AvP_MDP build (tools/build_duo.py). Window 0 = bank 1 (windows 1-7 =
|            banks 2-8: his banks 1-7 where he expects them), the 32X off (ADEN and nRES 0), and his ROM started
|            as from power-on: his SP and PC from 0 and 4 of window 0.
| Bank 31 is the EverDrive's battery RAM, kept on the SD card as MEGA/gamedata/<this ROM's name>/bram.srm (the
| header's RA entry, tools/build_duo.py). Tzar's save is at its start (avp_mdp.s), the test's at 0x10000 - the
| BootCamp's layout (slots at 0x10000). It is reached as avp_mdp.s does: RV = 1, bank 31 in window 7 (0x380000)
| for the moment, the W bit on only around the writes. Every RV = 1 routine runs from work RAM (0xFF8000).
        .equ    COMM0, 0xA15120
        .equ    COMM2, 0xA15122
        .equ    COMM4, 0xA15124
        .equ    COMM8, 0xA15128
        .equ    COMM10, 0xA1512A
        .equ    COMM12, 0xA1512C
        .equ    COMM14, 0xA1512E
        .equ    RAMCODE, 0xFF8000

        .text
        .global _start
_start:                                 /* 0x880800: from the start code (cold or hot) */
        bra.w   main
        .org    0x40
exc:    bra.s   exc                     /* 0x880840: any exception - stop here */
        .org    0x80
        rte                             /* 0x880880: H blank (masked) */
        .org    0xC0
        rte                             /* 0x8808C0: V blank (masked) */
        .org    0x100
        rte                             /* 0x880900: external (masked) */

main:
        move.w  #0x2700,sr
        lea     0x00FFFE00,sp
        move.b  #0x40,0xA10009          /* pad 1: TH an output */
        move.b  #0x40,0xA10003
        lea     ram_code(pc),a0
        lea     RAMCODE,a1
        move.w  #(ram_end-ram_code)/2-1,d0
1:      move.w  (a0)+,(a1)+
        dbra    d0,1b
        clr.w   COMM14
        clr.w   COMM8
        clr.l   COMM0                   /* the SH2s go: 'M_OK' and 'S_OK' answered */
        clr.l   COMM4

loop:                                   /* the 32X's VBLK (0xA1518A bit 15): the MD VDP's may be stuck */
1:      bsr     commands
        tst.w   0xA1518A
        bmi.b   1b                      /* in a blank: wait for the picture */
2:      bsr     commands
        tst.w   0xA1518A
        bpl.b   2b                      /* the picture: wait for the next blank */
        bsr     read_pad
        move.w  d0,COMM8
        bra.b   loop

| D32XR's COMM0 commands (answered: nothing behind them here) and the test's COMM14 ones
commands:
        move.w  COMM0,d0
        beq.b   1f
        andi.w  #0xFF00,d0
        cmpi.w  #0x0600,d0              /* the CD probe: no CD */
        bne.b   2f
        clr.w   COMM2
2:      clr.w   COMM0
1:      move.w  COMM14,d0
        cmpi.w  #0x4C44,d0              /* 'LD' */
        bne.b   1f
        jmp     RAMCODE+(r_load-ram_code)
1:      cmpi.w  #0x5356,d0              /* 'SV' */
        bne.b   1f
        jmp     RAMCODE+(r_save-ram_code)
1:      cmpi.w  #0x545A,d0              /* 'TZ' */
        bne.b   1f
        jmp     RAMCODE+(r_tzar-ram_code)
1:      rts

| the pad on port 1, 3 or 6 buttons -> SEGA_CTRL_* (1 = pressed)
read_pad:
        lea     0xA10003,a0
        move.b  #0x40,(a0)              /* TH = 1: C B R L D U */
        nop
        nop
        move.b  (a0),d1
        move.b  #0x00,(a0)              /* TH = 0: S A 0 0 D U */
        nop
        nop
        move.b  (a0),d2
        move.b  #0x40,(a0)
        not.b   d1
        not.b   d2
        moveq   #0,d0
        move.b  d1,d0
        andi.w  #0x3F,d0                /* U D L R B C = bits 0-5 */
        andi.w  #0x30,d2                /* A (bit 4) -> 6, START (bit 5) -> 7 */
        lsl.w   #2,d2
        or.w    d2,d0
        rts

| ---------------------------------------------------------------------------------------------------------
| copied to work RAM: RV = 1 inside only
        .align  2
ram_code:

r_load:
        move.b  #1,0xA15107
        move.w  #31,0xA130FE
        moveq   #0,d1
        cmpi.l  #0x41565052,0x390000    /* 'AVPR' at bank 31 + 0x10000 (window 7: 0x380000 + 0x10000) */
        bne.b   8f
        move.w  0x390004,d0
        move.w  0x390006,d2
        move.w  d0,d1
        add.w   d2,d1
        eori.w  #0x5A5A,d1
        cmp.w   0x390008,d1             /* the sum */
        bne.b   8f
        move.w  d0,COMM10
        move.w  d2,COMM12
        move.w  #0x4F4B,d1              /* 'OK' */
        bra.b   9f
8:      move.w  #0x4E4F,d1              /* 'NO' */
9:      move.w  #7,0xA130FE
        move.b  #0,0xA15107
        move.w  d1,COMM14
        rts

r_save:
        move.w  COMM10,d0
        move.w  COMM12,d2
        move.w  d0,d1
        add.w   d2,d1
        eori.w  #0x5A5A,d1
        move.b  #1,0xA15107
        move.w  #31,0xA130FE
        move.w  #0xA000,0xA130F0        /* W on for these writes only */
        move.l  #0x41565052,0x390000
        move.w  d0,0x390004
        move.w  d2,0x390006
        move.w  d1,0x390008
        move.w  #0x8000,0xA130F0
        move.w  #7,0xA130FE
        move.b  #0,0xA15107
        clr.w   COMM14
        rts

r_tzar:
        move.w  #0x2700,sr
        move.b  #1,0xA15107             /* RV = 1: the cart's registers take writes */
        move.w  #2,0xA130F2             /* windows 1-7 = banks 2-8 */
        move.w  #3,0xA130F4
        move.w  #4,0xA130F6
        move.w  #5,0xA130F8
        move.w  #6,0xA130FA
        move.w  #7,0xA130FC
        move.w  #8,0xA130FE
        move.w  #0x8001,0xA130F0        /* window 0 = bank 1: his ROM's start */
        move.b  #0,0xA15107
        clr.w   COMM14
        clr.l   COMM0
        clr.l   COMM4
        clr.l   COMM8
        clr.l   COMM12
        move.b  #0,0xA15101             /* ADEN = 0, nRES = 0: the 32X off, the SH2s held: his start is a cold one */
        movea.l 0x000000,sp             /* the cart at 0 again (the 32X off): his vectors */
        movea.l 0x000004,a0
        jmp     (a0)
        .align  2
ram_end:
