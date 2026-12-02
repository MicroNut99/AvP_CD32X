| avp_md.s - AvP CD32X: the 68000's additions, in the cart's bank 0 at 0x060000 (0x8E0000 for the 68000).
|
| The game's own 68000 program (7,020 bytes copied from cart 0xF5A to work RAM 0xFF8000) is kept; four places of
| it are patched by tools/build_cd32x.py to come here:
|   reset   cart 0x82A (the first 6 bytes: moveq #0,d0 / move.w #0x3FFF,d1)  -> jmp cd_boot
|   cmd 8   0xFF8FAC (the bank switch's 38 bytes)                            -> jsr hook8, then the write with RV = 1
|   cmd 47  0xFF8C70 (movea.l #0xA15122,a0: the music start / stop)          -> jmp hook47
|   vblank  0xFF9740 (tst.w 0xFFFFC768: the main loop's once-a-frame work)   -> jsr hook_vb
| The 68000 runs with its interrupts masked from reset on (the game never changes SR), so nothing here
| needs to think about them.
|
| Registers: the game's command handlers may change d0, d1, a0, a1 only (its main loop keeps the sound mixer
| in d2-d7 / a2-a5; the dispatcher saves d2-d3 / a2). Everything here keeps to that.
|
| State is kept in the Sega CD's command registers, which the 68000 can read back (work RAM is the game's):
|   0xA1200E  the flag the Sub-CPU follows (a count, +1 a command)     0xA12010  the command word
|   0xA1201C  the bank last put in slot 4 (cmd 8)                       0xA1201E  what plays: 0, 1 a screen's
|                                                                                 music, 2 a level's track
        .text
        .global _start
_start:
        bra.w   cd_boot

| filled by tools/build_cd32x.py: (key, track, how) triples, how 1 = repeat, 2 = once; 0xFF ends a list
        .ascii  "AVPCDTAB"
        .global st_table, lvl_table
st_table:                               /* the music screens: key = the group (12-14) cmd 47 now carries */
        .fill   3*8, 1, 0xFF
lvl_table:                              /* the levels: the first bank of their group, in slot 2 */
        .fill   3*16, 1, 0xFF

| ---------------------------------------------------------------------------------------------------------
| reset: the Sega CD from the cartridge (as edboot/edcd_md.s, CD32X-BootCamp), then on into the game.
| No RV and no mapper write here: the 32X's boot ROMs may still be loading the SH2s' start from this cart.
        .global cd_boot
cd_boot:
        move.w  #0x2700,sr
        cmpi.l  #0x53454741,0x400100    /* "SEGA": a Sega CD's BIOS at 0x400000 */
        bne     boot_out
        lea     bios_list(pc),a2
1:      move.l  (a2)+,d0
        beq.b   2f
        movea.l d0,a0
        bsr     is_subbios
        beq.b   4f
        bra.b   1b
2:      lea     0x410000,a0             /* not at a known place: look for it */
3:      bsr     is_subbios
        beq.b   4f
        lea     0x100(a0),a0
        cmpa.l  #0x420000,a0
        blo.b   3b
        bra     boot_out                /* no Sub-CPU BIOS: the game without CD audio */
4:      move.l  a0,d7

        move.w  #0xFF00,0xA12002
        move.b  #0x03,0xA12001
        move.b  #0x02,0xA12001
        move.b  #0x00,0xA12001
        move.l  #100000,d1
5:      move.b  #0x02,0xA12001          /* bus request, until granted */
        btst    #1,0xA12001
        bne.b   6f
        subq.l  #1,d1
        bne.b   5b
        bra     boot_out
6:      move.w  #0x0002,0xA12002

        lea     0x420000,a0             /* PRG-RAM 0x00000-0x1FFFF */
        move.w  #0x20000/4-1,d0
7:      clr.l   (a0)+
        dbra    d0,7b

        pea     0x420000
        move.l  d7,-(sp)
        jsr     Kos_Decomp
        addq.l  #8,sp

        lea     sub_bin(pc),a0          /* the Sub-CPU program -> 0x6000 */
        lea     0x426000,a1
        move.w  #(sub_bin_end-sub_bin)/2-1,d0
8:      move.w  (a0)+,(a1)+
        dbra    d0,8b

        move.b  #0x00,0xA1200E
        clr.w   0xA12010
        clr.w   0xA1201C
        clr.w   0xA1201E
        move.b  #0x2A,0xA12002          /* write protect 0x0000-0x53FF (its BIOS) */
        move.w  #10000,d1
9:      move.b  #0x01,0xA12001          /* run */
        btst    #0,0xA12001
        bne.b   boot_out
        dbra    d1,9b
boot_out:
        moveq   #0,d0                   /* the game's own first two instructions, then on at 0x830 */
        move.w  #0x3FFF,d1
        jmp     0x880830

| a0 = a place in the Sega CD's ROM: Z = 1 if the packed Sub-CPU BIOS starts there (edcd_md.s is_subbios)
is_subbios:
        lea     0x6D(a0),a1
        lea     t_sega(pc),a3
        moveq   #3,d0
1:      cmpm.b  (a1)+,(a3)+
        dbne    d0,1b
        beq.b   9f
        lea     0x6D(a0),a1
        lea     t_wonder(pc),a3
        moveq   #5,d0
2:      cmpm.b  (a1)+,(a3)+
        dbne    d0,2b
9:      rts

| ---------------------------------------------------------------------------------------------------------
| cmd 8 (the SH2's set_bank: COMM0 = 0x0800 | slot, COMM2 = bank). In: a1 = COMM0. Out: d1 = the bank,
| a1 = the slot's register (0xA130F0 + 2 x slot, written as a word with RV = 1 by the patched handler -
| with the 32X on, the cart takes register writes only then: CD32X-BootCamp docs/12, console 25 Oct 2026).
| Keeps the slot-4 bank for hook47; a level's group in slot 2 starts its track.
        .global hook8
hook8:
        move.w  a1,d0
        andi.w  #7,d0
        move.w  0xA15122,d1
        cmpi.w  #4,d0
        bne.b   1f
        move.w  d1,0xA1201C
1:      cmpi.w  #2,d0
        bne.b   3f
        move.w  d1,-(sp)                /* find and cd_send use d0 / d1: the slot and the bank come back after */
        lea     lvl_table(pc),a0
        bsr     find
        beq.b   2f
        move.w  #2,0xA1201E             /* a level's track */
        bsr     cd_send
2:      move.w  (sp)+,d1
        moveq   #2,d0                   /* the slot again */
3:      add.w   d0,d0
        lea     0xA130F0,a1
        adda.w  d0,a1
        rts

| ---------------------------------------------------------------------------------------------------------
| cmd 47 (the SH2's music: COMM2 = 0xFFFF stop, else start the .ST stream its group put at cart 0x200000).
| COMM2 is the music's group (the SH2 patched). A screen whose music is a CD track: play it and answer, no stream. Stop: the CD too, if a screen's
| music plays (a level's track runs on). Anything else: the game's own code.
        .global hook47
hook47:
        move.w  0xA15122,d0
        cmpi.w  #-1,d0
        beq.b   2f
        move.w  d0,d1                   /* the music's group (12 title, 13 select, 14 ending: the SH2's play_music
                                           patched to send it in place of its volume, 22) */
        lea     st_table(pc),a0
        bsr     find
        beq.b   9f
        move.w  #1,0xA1201E             /* a screen's music */
        bsr     cd_send
        jmp     0xFF87C2                /* the game's "done": COMM0 = 0, back to the main loop */
2:      cmpi.w  #1,0xA1201E
        bne.b   9f
        clr.w   0xA1201E
        move.w  #0x0300,d0
        bsr     cd_send
9:      movea.l #0xA15122,a0            /* the game's own instruction, then its code */
        jmp     0xFF8C76

| a0 = a list of (bank, track, how), d1 = the bank. Z = 0 and d0 = how << 8 | track when found (track not 0)
find:
1:      move.b  (a0)+,d0
        cmpi.b  #0xFF,d0
        beq.b   8f
        cmp.b   d1,d0
        beq.b   2f
        addq.l  #2,a0
        bra.b   1b
2:      moveq   #0,d0
        move.b  1(a0),d0
        lsl.w   #8,d0
        move.b  (a0),d0
        tst.b   (a0)
        rts                             /* Z = 1 if the track is 0 */
8:      moveq   #0,d0
        rts

| d0 = the command word for the Sub-CPU; uses d0
cd_send:
        move.w  d0,0xA12010
        move.b  0xA1200E,d0
        addq.b  #1,d0
        move.b  d0,0xA1200E
        rts

| ---------------------------------------------------------------------------------------------------------
| the main loop's once-a-frame work: the Sub-CPU's level 2 interrupt first (its BIOS counts on one a frame:
| edcd_md.s 'frame'), then the game's own tst.w - its flags go back with the rts.
        .global hook_vb
hook_vb:
        ori.w   #0x0100,0xA12000        /* IFL2 */
        tst.w   0xFFFFC768
        rts

        .align  2
bios_list:
        .long   0x415800, 0x416000, 0x41AD00, 0
t_sega:
        .ascii  "SEGA"
t_wonder:
        .ascii  "WONDER"

        .align  2
sub_bin:
        .incbin "build/avp_sub.bin"
        .align  2
sub_bin_end:
