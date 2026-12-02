| md_main.s - the 68000 program of the 14 MB MD+ template (Mega EverDrive PRO + 32X, no Sega CD).
| At cart 0x800, run at 0x880800 after the standard 32X start code (sh2/crt0.s).
|
| It does, for the SH2s (sh2/cart.c is their side):
|   - releases both SH2s at the start (COMM0 'M_OK', COMM4 'S_OK' cleared);
|   - reads pad 1 at every vertical blank (the 32X's VBLK) into COMM8 (32x.h's SEGA_CTRL_* bits, 1 = pressed);
|   - answers D32XR's COMM0 commands that sh2/marshw.c sends (Mars_Init's CD probe 0x06xx: COMM2 = 0, no CD);
|   - serves the template's commands in COMM14, arguments in COMM10 / COMM12; done = COMM14 back to 0:
|       'BK' 0x424B  window COMM12 (1-7) = bank COMM10 (0-27)            the cart's 512 KB banks (SSF)
|       'MP' 0x4D50  MD+: play track COMM10, COMM12 = 1 repeating / 0 once   -> COMM10 = 1 played, 0 no MD+
|       'MS' 0x4D53  MD+: stop                                              -> COMM10 = 1 / 0 as above
|       'SR' 0x5352  save RAM read: the word at bank 31 + COMM10 (even, the first 64 KB) -> COMM12
|       'SW' 0x5357  save RAM write: COMM12 to bank 31 + COMM10 (even, the first 64 KB)
|
| The console's rules it keeps (docs/02_RULES.md):
|   - the cart's registers (0xA130F0-FE) take writes only while RV = 1 (0xA15107 bit 0); with RV = 1 the cart
|     leaves 0x880000 and is at 0x000000, so every RV = 1 routine runs from work RAM (copied to RAMCODE);
|   - an SH2 that reads the cart while RV = 1 gets garbage (console, EverDrive): the SH2 that sent the command
|     waits on COMM14 from SDRAM, and the other SH2 must not run cart code meanwhile (sh2/cart.c);
|   - the W bit (CTRL0 0x2000, with P 0x8000) only around a write to the cart's RAM, then off;
|   - MD+ (krikzz mdp.sv): 0xCD54 at 0x03F7FA (window 0) opens its registers, the command at 0x03F7FE; it is
|     probed once ("RATE" at 0x03F7F6 / F8) at the first music command. 0x03F7F6-0x03FFFF of bank 0 is kept free
|     (tools/mkrom.py). Nothing is ever written to 0xA12000 (it would put MD+ in its Mega-CD mode);
|   - bank 31 is the EverDrive's battery RAM, kept on the SD card as MEGA/gamedata/<ROM name>/bram.srm because
|     the header declares save RAM (tools/mkrom.py); banks 28-30 are the EverDrive's; page 7 is never used else.
| Window 7 holds bank 31 only inside a save command; the bank the game gave it is put back.
| From the BootCamp (MicroNut99/CD32X-BootCamp: mdplus/merge_nocd.py, docs/14) and AvP CD32X's MD+ build.
        .equ    COMM0, 0xA15120
        .equ    COMM2, 0xA15122
        .equ    COMM4, 0xA15124
        .equ    COMM8, 0xA15128
        .equ    COMM10, 0xA1512A
        .equ    COMM12, 0xA1512C
        .equ    COMM14, 0xA1512E
        .equ    RV, 0xA15107
        .equ    CTRL0, 0xA130F0
        .equ    P, 0x8000               /* CTRL0: P (and window 0 = bank 0) */
        .equ    PW, 0xA000              /* P + W */
        .equ    RAMCODE, 0xFF8000
        .equ    STATE, 0xFF7F00         /* the windows' banks (8 words), MD+ state */
        .equ    WIN, STATE              /* WIN + 2 * n: the bank in window n */
        .equ    MDP, STATE+0x10         /* 0 not asked, 1 there, 2 not there */

        .text
        .global _start
_start:                                 /* 0x880800: from the start code */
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
        lea     WIN,a0                  /* the EverDrive starts an SSF ROM with bank n in window n */
        moveq   #0,d0
2:      move.w  d0,(a0)+
        addq.w  #1,d0
        cmpi.w  #8,d0
        bne.b   2b
        clr.w   MDP
        clr.w   COMM14
        clr.w   COMM8
        clr.l   COMM0                   /* the SH2s go */
        clr.l   COMM4

loop:
1:      bsr     commands
        tst.w   0xA1518A                /* the 32X's VBLK (the MD VDP's flag may be stuck while its display is off) */
        bmi.b   1b
2:      bsr     commands
        tst.w   0xA1518A
        bpl.b   2b
        bsr     read_pad
        move.w  d0,COMM8
        bra.b   loop

commands:
        move.w  COMM0,d0                /* D32XR's (marshw.c): answered, nothing behind them */
        beq.b   1f
        andi.w  #0xFF00,d0
        cmpi.w  #0x0600,d0
        bne.b   2f
        clr.w   COMM2
2:      clr.w   COMM0
1:      move.w  COMM14,d0
        beq.b   9f
        cmpi.w  #0x424B,d0              /* 'BK' */
        bne.b   1f
        jmp     RAMCODE+(r_bank-ram_code)
1:      cmpi.w  #0x4D50,d0              /* 'MP' */
        beq.b   mdplus
        cmpi.w  #0x4D53,d0              /* 'MS' */
        beq.b   mdplus
        cmpi.w  #0x5352,d0              /* 'SR' */
        bne.b   1f
        jmp     RAMCODE+(r_sread-ram_code)
1:      cmpi.w  #0x5357,d0              /* 'SW' */
        bne.b   1f
        jmp     RAMCODE+(r_swrite-ram_code)
1:      clr.w   COMM14                  /* not known: answered */
9:      rts

| MD+: probed once, then 0x12tt (repeat) / 0x11tt (once) / 0x1300 (stop)
mdplus:
        tst.w   MDP
        bne.b   1f
        jsr     RAMCODE+(r_probe-ram_code)
        move.w  #1,MDP
        cmpi.l  #0x52415445,d1          /* "RATE" */
        beq.b   1f
        move.w  #2,MDP
1:      cmpi.w  #1,MDP
        beq.b   2f
        clr.w   COMM10                  /* no MD+: 0 */
        clr.w   COMM14
        rts
2:      move.w  #0x1300,d0
        cmpi.w  #0x4D53,COMM14
        beq.b   3f
        move.w  COMM10,d0
        andi.w  #0x00FF,d0
        tst.w   COMM12
        beq.b   4f
        ori.w   #0x1200,d0              /* repeating */
        bra.b   3f
4:      ori.w   #0x1100,d0              /* once */
3:      jsr     RAMCODE+(r_mdp-ram_code)
        move.w  #1,COMM10
        clr.w   COMM14
        rts

| pad 1, 3 or 6 buttons -> SEGA_CTRL_* (1 = pressed)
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
| copied to work RAM; RV = 1 inside only
        .align  2
ram_code:

r_bank:                                 /* window COMM12 (1-7) = bank COMM10 */
        move.w  COMM12,d0
        andi.w  #7,d0
        beq.b   9f                      /* (window 0 stays: the program is there) */
        move.w  COMM10,d1
        add.w   d0,d0
        lea     WIN,a0
        move.w  d1,0(a0,d0.w)
        lea     CTRL0,a0
        move.b  #1,RV
        move.w  d1,0(a0,d0.w)
        move.b  #0,RV
9:      clr.w   COMM14
        rts

r_sread:                                /* COMM12 = the word at bank 31 + COMM10 (0-0xFFFE: the first 64 KB) */
        moveq   #0,d0
        move.w  COMM10,d0
        andi.w  #0xFFFE,d0
        movea.l #0x380000,a0
        adda.l  d0,a0
        move.b  #1,RV
        move.w  #31,0xA130FE
        move.w  (a0),d1
        move.w  WIN+14,0xA130FE
        move.b  #0,RV
        move.w  d1,COMM12
        clr.w   COMM14
        rts

r_swrite:                               /* COMM12 to bank 31 + COMM10 */
        moveq   #0,d0
        move.w  COMM10,d0
        andi.w  #0xFFFE,d0
        move.w  COMM12,d1
        movea.l #0x380000,a0
        adda.l  d0,a0
        move.b  #1,RV
        move.w  #31,0xA130FE
        move.w  #PW,CTRL0               /* W on for this write only */
        move.w  d1,(a0)
        move.w  #P,CTRL0
        move.w  WIN+14,0xA130FE
        move.b  #0,RV
        clr.w   COMM14
        rts

r_probe:                                /* d1 = 0x03F7F6 / F8 after the open: "RATE" with MD+ */
        move.b  #1,RV
        move.w  #PW,CTRL0
        move.w  #0xCD54,0x03F7FA
        move.w  #P,CTRL0
        move.w  0x03F7F6,d1
        swap    d1
        move.w  0x03F7F8,d1
        move.b  #0,RV
        rts

r_mdp:                                  /* d0 = an MD+ command: waits (~1 ms at most) while MD+ is busy */
        move.w  #30,d2
1:      move.b  #1,RV
        move.w  0x03F7FE,d1
        move.b  #0,RV
        tst.w   d1
        beq.b   2f
        moveq   #20,d1
3:      dbra    d1,3b
        dbra    d2,1b
2:      move.b  #1,RV
        move.w  #PW,CTRL0
        move.w  #0xCD54,0x03F7FA
        move.w  #0x0000,0x03F7FC
        move.w  d0,0x03F7FE
        move.w  #P,CTRL0
        move.b  #0,RV
        rts
        .align  2
ram_end:
