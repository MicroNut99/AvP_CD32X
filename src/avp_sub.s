| avp_sub.s - AvP CD32X: the Sega CD's Sub-CPU program, at PRG-RAM 0x6000 (cartridge mode).
|
| CD audio and the save for the 68000. The 68000 (src/avp_md.s) writes a command word into COMCMD0
| (main 0xA12010, here 0xFF8010) and then changes its flag byte (main 0xA1200E, here 0xFF800E):
|   0x01tt  play track tt, repeating        0x02tt  play track tt once        0x0300  stop
|   0x04nn  save chunk nn (12 bytes) -> COMSTAT1-6      0x05nn  COMCMD1-6 -> save chunk nn
|   0x0600  write the save to the backup RAM            0x0700  (boot) the save is read: go on to the drive
| At the start, before the drive: the backup RAM file AVP32X_SAVE read (COMSTAT6 = 1 if there was one, then
| COMSTAT7 = 'BR'); chunks are served until 0x0700 (or ~5 s without a command).
| Only the latest command counts. The answer is the flag echoed in 0xFF800F once it is done, and 'OK' in
| COMSTAT0 (0xFF8020) once the drive has read the disc's track list.
| BIOS calls as the CD32X stack makes them (stack/subcpu/cdfs.s InitCD, main.c cdda_start): wait until the
| BIOS is idle (CDBSTAT bit 15 clear) before every call, DRVINIT then the track list, CDCSTOP + MSCSTOP +
| FDRSET before MSCPLAYR / MSCPLAY1.
        .text
sp_header:
        .asciz  "MAIN-SUBCPU"
        .word   0x0001,0x0000
        .long   0x00000000
        .long   0x00000000
        .long   sp_offsets-sp_header
        .long   0x00000000
sp_offsets:
        .word   sp_init-sp_offsets
        .word   sp_main-sp_offsets
        .word   sp_int2-sp_offsets
        .word   sp_user-sp_offsets
        .word   0x0000

        .equ    CDBIOS, 0x5F22
        .equ    MAINFLAG, 0x800E        /* 0xFF800E, as an absolute short */
        .equ    SUBFLAG, 0x800F
        .equ    COMCMD0, 0x8010
        .equ    COMSTAT0, 0x8020
        .equ    BURAM, 0x5F16
        .equ    BWORK, 0x10000          /* PRG-RAM: the BIOS's backup RAM work area (0x640) */
        .equ    BSTR, 0x10700           /* its 12-byte string */
        .equ    SAVE, 0x10800           /* the save: 2,576 bytes in 41 blocks of 64 */
        .equ    BLOCKS, 41

sp_init:
        andi.b  #0xE2,0x8003.w          /* 2M Word RAM, priority mode off (as edcd_sp.s) */
        clr.w   COMSTAT0.w
        clr.l   0x802C.w                /* COMSTAT6-7 */
        rts

| the 68000 raises level 2 at every vertical blank (src/avp_md.s hook_vb): count it
sp_int2:
        addq.l  #1,ticks
sp_user:
        rts

sp_main:
        lea     SAVE,a0                 /* the save: clear, then the file if there is one */
        move.w  #BLOCKS*64/4-1,d0
1:      clr.l   (a0)+
        dbra    d0,1b
        lea     BWORK,a0
        lea     BSTR,a1
        moveq   #0,d0                   /* BRMINIT */
        bsr     buram
        bcs.b   2f
        st      bram_ok
        lea     save_name(pc),a0
        lea     SAVE,a1
        moveq   #3,d0                   /* BRMREAD */
        bsr     buram
        bcs.b   2f
        move.w  #1,0x802C.w             /* COMSTAT6 = 1: there was a file */
2:      move.w  #0x4252,0x802E.w        /* COMSTAT7 = 'BR' */
        moveq   #0,d7                   /* the last flag done (the 68000 starts at 0) */
        move.l  ticks,d5
3:      move.b  MAINFLAG.w,d0           /* serve the save's chunks until 0x0700 */
        cmp.b   d7,d0
        bne.b   4f
        move.l  ticks,d0
        sub.l   d5,d0
        cmpi.l  #300,d0                 /* ~5 s without a command: on */
        bhs.b   drive
        bra.b   3b
4:      move.b  d0,d7
        move.w  COMCMD0.w,d1
        move.w  d1,d2
        lsr.w   #8,d2
        cmpi.w  #4,d2
        bne.b   5f
        bsr     get_chunk
5:      move.b  d7,SUBFLAG.w
        move.l  ticks,d5
        cmpi.w  #7,d2
        bne.b   3b

drive:
        moveq   #3,d6                   /* DRVINIT, up to 3 times (cdfs.s InitCD) */
1:      bsr     wait_ready
        lea     drv_parms(pc),a0
        move.w  #0x0010,d0              /* DRVINIT */
        bsr     bios
        move.l  ticks,d5
        move.l  #200000,d4              /* pass limit if the ticks stand still */
2:      moveq   #2,d1
        move.w  #0x0083,d0              /* CDBTOCREAD track 2: the list is in when it answers 2 */
        bsr     bios
        cmpi.b  #2,d0
        beq.b   4f
        move.l  ticks,d0
        sub.l   d5,d0
        cmpi.l  #180,d0                 /* ~3 s */
        bhs.b   3f
        subq.l  #1,d4
        bne.b   2b
3:      subq.w  #1,d6
        bne.b   1b
4:      move.w  #0x4F4B,COMSTAT0.w      /* 'OK' */

loop:   move.b  MAINFLAG.w,d0
        cmp.b   d7,d0
        bne.b   cmd
        move.w  #200,d0
5:      dbra    d0,5b                   /* do not hammer the register */
        bra.b   loop
cmd:    move.b  d0,d7
        move.w  COMCMD0.w,d1
        move.w  d1,d2
        lsr.w   #8,d2
        andi.w  #0xFF,d1
        cmpi.w  #1,d2
        beq.b   play_r
        cmpi.w  #2,d2
        beq.b   play_1
        cmpi.w  #4,d2
        beq.b   c_get
        cmpi.w  #5,d2
        beq.b   c_put
        cmpi.w  #6,d2
        beq.b   c_write
        cmpi.w  #3,d2
        beq.b   stop
done:   move.b  d7,SUBFLAG.w
        bra.b   loop

play_r: move.w  #0x0013,d3              /* MSCPLAYR */
        bra.b   play
play_1: move.w  #0x0012,d3              /* MSCPLAY1 */
play:   move.w  d1,track
        bsr     wait_ready
        move.w  #0x0089,d0              /* CDCSTOP */
        bsr     bios
        move.w  #0x0002,d0              /* MSCSTOP */
        bsr     bios
        move.w  #0x0085,d0              /* FDRSET: full volume */
        move.w  #0x0400,d1
        bsr     bios
        lea     track,a0
        move.w  d3,d0
        bsr     bios
        bra.b   done
stop:   bsr     wait_ready
        move.w  #0x0002,d0              /* MSCSTOP */
        bsr     bios
        bra.b   done

c_get:  bsr     get_chunk
        bra     done
c_put:  andi.w  #0xFF,d1                /* COMCMD1-6 -> chunk nn */
        mulu.w  #12,d1
        lea     SAVE,a0
        adda.l  d1,a0
        lea     0x8012.w,a1
        move.l  (a1)+,(a0)+
        move.l  (a1)+,(a0)+
        move.l  (a1)+,(a0)+
        bra     done
c_write:
        tst.b   bram_ok
        beq     done
        lea     save_param(pc),a0
        lea     SAVE,a1
        moveq   #4,d0                   /* BRMWRITE */
        bsr     buram
        bra     done

| d1 = the command word: chunk (d1 & 0xFF) -> COMSTAT1-6
get_chunk:
        andi.w  #0xFF,d1
        mulu.w  #12,d1
        lea     SAVE,a0
        adda.l  d1,a0
        lea     0x8022.w,a1
        move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        move.l  (a0)+,(a1)+
        rts

| a backup RAM call (BIOS _BURAM), keeping d2-d7 / a2-a6 (as the stack's bram_call); C = 1 on an error
buram:  movem.l d2-d7/a2-a6,-(sp)
        jsr     BURAM.w
        movem.l (sp)+,d2-d7/a2-a6       /* movem keeps the flags */
        rts

| a BIOS call that keeps d2-d7 / a2-a6 (the stack's scd.c saves them around every call)
bios:   movem.l d2-d7/a2-a6,-(sp)
        jsr     CDBIOS.w
        movem.l (sp)+,d2-d7/a2-a6
        rts

| until the BIOS is idle (CDBSTAT: status word bit 15 = 0), at most ~2 s; uses d0-d1, a0
wait_ready:
        movem.l d2-d3,-(sp)
        move.l  ticks,d2
        move.l  #100000,d3
1:      move.w  #0x0081,d0              /* CDBSTAT -> a0 */
        bsr     bios
        tst.w   (a0)
        bpl.b   2f
        move.l  ticks,d0
        sub.l   d2,d0
        cmpi.l  #120,d0
        bhs.b   2f
        subq.l  #1,d3
        bne.b   1b
2:      movem.l (sp)+,d2-d3
        rts

        .align  2
drv_parms:
        .byte   0x01, 0xFF              /* first track 1, last: all */
        .align  2
track:  .word   0
ticks:  .long   0
bram_ok: .byte  0
save_name:
        .ascii  "AVP32X_SAVE"           /* 11 characters, A-Z 0-9 _ */
        .align  2
save_param:
        .ascii  "AVP32X_SAVE"
        .byte   0                       /* normal mode (not protected) */
        .word   BLOCKS
