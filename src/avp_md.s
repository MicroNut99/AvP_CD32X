| avp_md.s - AvP CD32X: the 68000's additions, in the cart's bank 0 at 0x060000 (0x8E0000 for the 68000).
|
| The game's own 68000 program (7,020 bytes copied from cart 0xF5A to work RAM 0xFF8000) is kept; four places of
| it are patched by tools/build_cd32x.py to come here:
|   reset   cart 0x82A (the first 6 bytes: moveq #0,d0 / move.w #0x3FFF,d1)  -> jmp cd_boot
|   cmd 8   0xFF8FAC (the bank switch's 38 bytes)                            -> jsr hook8, then the write with RV = 1
|   cmd 47  0xFF8C70 (movea.l #0xA15122,a0: the music start / stop)          -> jmp hook47
|   vblank  0xFF9740 (tst.w 0xFFFFC768: the main loop's once-a-frame work)   -> jsr hook_vb
|   load    0xFF9900 (the save read from Sega's SRAM at boot)               -> jsr cd_load: from the Sega CD's backup RAM
|   save    0xFF8B52 (command 31's byte write to Sega's SRAM)               -> jsr cd_dirty: the backup RAM file is
|                                                                              written once the writes stop (hook_vb)
| The 68000 runs with its interrupts masked from reset on (the game never changes SR), so nothing here
| needs to think about them.
|
| Registers: the game's command handlers may change d0, d1, a0, a1 only (its main loop keeps the sound mixer
| in d2-d7 / a2-a5; the dispatcher saves d2-d3 / a2). Everything here keeps to that.
|
| The game's save: 2,576 bytes at 0xFF9C50 (its slots, options, scores), loaded at boot, changed a byte at a time by
| command 31. Here it goes to one file of the Sega CD's backup RAM, AVP32X_SAVE (41 blocks).
|
| State: 0xA1200E the flag the Sub-CPU follows (a count, +1 a command), 0xA12010 the command word, 0xA12012-1C the
| data of a save chunk, 0xA1201E 'C' << 8 | what plays (0 nothing, 1 a screen's music) - 'C' = the Sub-CPU was
| started; work RAM 0xFFF800-0xFFF805 (above everything the game uses, below its stack): the save's state.
        .equ    DIRTY, 0xFFF800         /* frames since the last save write; 0 = nothing to write */
        .equ    XFER, 0xFFF802          /* the next chunk to send; -1 = no transfer */
        .equ    SAVEBUF, 0xFF9C50
        .equ    CHUNKS, 215             /* 2,576 bytes / 12 a chunk */
        .text
        .global _start
_start:
        bra.w   cd_boot

| filled by tools/build_cd32x.py: (key, track, how) triples, how 1 = repeat, 2 = once; 0xFF ends a list
        .ascii  "AVPCDTAB"
        .global st_table
st_table:                               /* the music screens: key = the group (12-14) cmd 47 now carries */
        .fill   3*8, 1, 0xFF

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
        move.w  #0x4300,0xA1201E        /* 'C': the Sub-CPU is there */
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
        .global hook8
hook8:
        move.w  a1,d0
        andi.w  #7,d0
        add.w   d0,d0
        move.w  0xA15122,d1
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
        move.w  #0x4301,0xA1201E        /* a screen's music */
        bsr     cd_send
        jmp     0xFF87C2                /* the game's "done": COMM0 = 0, back to the main loop */
2:      cmpi.w  #0x4301,0xA1201E
        bne     9f
        move.w  #0x4300,0xA1201E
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

| d0 = the command word for the Sub-CPU; uses d0. Waits (a while at most) for the last command to be taken
cd_send:
        move.w  d0,-(sp)
        move.w  #20000,d0
1:      bsr     acked
        beq.b   2f
        dbra    d0,1b
2:      move.w  (sp)+,d0
        move.w  d0,0xA12010
        move.b  0xA1200E,d0
        addq.b  #1,d0
        move.b  d0,0xA1200E
        rts

| Z = 1 when the Sub-CPU has done the last command (its flag = ours); uses nothing else
acked:
        move.l  d0,-(sp)
        move.b  0xA1200F,d0
        cmp.b   0xA1200E,d0
        movem.l (sp)+,d0                /* movem: the flags stay */
        rts

| ---------------------------------------------------------------------------------------------------------
| the main loop's once-a-frame work: the Sub-CPU's level 2 interrupt first (its BIOS counts on one a frame:
| edcd_md.s 'frame'), the save's transfer (one chunk a frame), then the game's own tst.w - its flags go back with
| the rts. Uses d0, d1, a0, a1 only.
        .global hook_vb
hook_vb:
        ori.w   #0x0100,0xA12000        /* IFL2 */
        cmpi.b  #0x43,0xA1201E          /* no Sub-CPU: nothing to save to */
        bne     9f
        move.w  XFER,d0
        bpl.b   2f
        move.w  DIRTY,d0                /* no transfer: a quiet second after the last write starts one */
        beq.b   9f
        addq.w  #1,d0
        move.w  d0,DIRTY
        cmpi.w  #60,d0
        blo.b   9f
        clr.w   DIRTY
        clr.w   XFER
        bra     9f
2:      bsr     acked                   /* the last chunk taken? */
        bne     9f
        cmpi.w  #CHUNKS,d0
        blo.b   3f
        move.w  #-1,XFER                /* all sent: write the file */
        move.w  #0x0600,d0
        bsr     cd_send
        bra     9f
3:      addq.w  #1,XFER
        move.w  d0,d1
        mulu.w  #12,d1
        lea     SAVEBUF,a0
        adda.l  d1,a0
        lea     0xA12012,a1
        move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        ori.w   #0x0500,d0
        bsr     cd_send
9:      tst.w   0xFFFFC768
        rts

| command 31 wrote a byte of the save (into 0xFF9C50 + offset, the game's own code did that): mark it
        .global cd_dirty
cd_dirty:
        move.w  #1,DIRTY
        rts

| boot: the save from the backup RAM into 0xFF9C50, in place of the game's read of Sega's SRAM. The Sub-CPU says
| 'BR' in COMSTAT7 once it has read the file, COMSTAT6 = 1 if there was one; then chunk n comes in COMSTAT1-6 for
| command 0x04nn; 0x0700 lets it go on to the drive. Uses d0, d1, a0, a1 (the game's init uses those freely).
        .global cd_load
cd_load:
        move.w  #-1,XFER
        clr.w   DIRTY
        cmpi.b  #0x43,0xA1201E
        bne     9f
        move.w  #400,d1                 /* ~7 s: the Sub-CPU's BIOS starts first */
1:      cmpi.w  #0x4252,0xA1202E
        beq.b   2f
        bsr     frame
        dbra    d1,1b
        bra     9f
2:      cmpi.w  #1,0xA1202C
        bne     8f                      /* no file: the buffer stays as the reset cleared it */
        moveq   #0,d1
        lea     SAVEBUF,a0
3:      move.w  d1,d0
        ori.w   #0x0400,d0
        bsr     cd_send
        move.w  #60000,d0
4:      bsr     acked
        beq.b   5f
        dbra    d0,4b
        bra     8f
5:      lea     0xA12022,a1
        move.l  (a1)+,(a0)+
        move.l  (a1)+,(a0)+
        cmpi.w  #CHUNKS-1,d1            /* the last chunk is 8 bytes: 0xFFA660 is the game's (a table) */
        beq.b   6f
        move.l  (a1)+,(a0)+
6:      addq.w  #1,d1
        cmpi.w  #CHUNKS,d1
        blo.b   3b
8:
        .ifdef  TESTSAVE                /* test build only: a pattern where there was no file, written back */
        cmpi.w  #1,0xA1202C
        beq.b   7f
        lea     SAVEBUF,a0
        moveq   #0,d0
71:     move.b  d0,(a0)+
        addq.w  #7,d0
        cmpa.l  #SAVEBUF+2576,a0
        blo.b   71b
7:      move.w  #1,DIRTY
        .endif
        move.w  #0x0700,d0
        bsr     cd_send
9:      rts

| about 1/60 s, then the Sub-CPU's level 2 interrupt (edcd_md.s 'frame'); uses d0
frame:
        move.w  #12700,d0
1:      dbra    d0,1b
        ori.w   #0x0100,0xA12000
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
