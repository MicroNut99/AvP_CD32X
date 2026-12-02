| avp_mdp.s - AvP CD32X, the MD+ build: the music from the EverDrive PRO's SD card (MD+), no Sega CD, the save in
| the EverDrive's save RAM (bank 31, kept on the SD card as the game's .srm). In the cart's bank 0 at 0x060000
| (0x8E0000 for the 68000), in place of avp_md.s.
|
| Patched into the game's 68000 program by tools/build_cd32x.py --mdp:
|   cmd 8   0xFF8FAC (the bank switch)      -> jsr hook8, then the write with RV = 1 (as avp_md.s)
|   cmd 47  0xFF8C70 (music start / stop)   -> jmp hook47: an MD+ command
|   load    0xFF9900 (the save at boot)     -> jsr cd_load: the RAM code, MD+ probed (the save not yet)
|   cmd 30  0xFF8B8C (a save byte read)     -> jsr cd_first: the first time, the save read from bank 31
|   save    0xFF8B52 (command 31's byte)    -> jsr cd_dirty: the byte (and the sum) into bank 31
| The Sega CD is never touched (no 0xA12xxx access): a write there puts MD+ in its Mega-CD mode (CD32X-BootCamp
| docs/14). MD+ (krikzz mdp.sv): 0xCD54 at cart 0x03F7FA opens its registers, a command at 0x03F7FE (0x11tt once,
| 0x12tt repeating, 0x1300 stop); "RATE" at 0x03F7F6 / F8 while open. They stay open, as OutRun CD32X's: the
| build moves F234.PIC, the only thing that was at 0x03F7F6-0x03FFFF of bank 0, to 0x058000.
| Every access with RV = 1 runs from work RAM (RAMCODE): with RV = 1 the cart leaves 0x880000 and appears at 0.
| With the EverDrive, an SH2's cart read while RV = 1 returns garbage (console, 26 Oct 2026), and AvP's SH2s run their
| code from the cart. So RV = 1 only inside a command the master SH2 is waiting on (as the game's own command 8):
| the save is read at the SH2's first save-byte read, not at boot, where the master runs free (ares: it crashed).
|
| Bank 31 (the first bytes of the .srm): 'AVPS' at 0, at 4 the sum of the save's bytes (16 bits), the game's 2,576
| save bytes from 0x10. No 'AVPS' or a wrong sum (a new .srm) = no save: the buffer and the bank start at zeros.
| Command 31 is the only writer (the SH2 sends the bytes that changed, one a command, and waits for each): the
| byte and the new sum go to the bank inside it, with the SH2 master waiting, as every cart access with RV = 1.
| Registers: the game's command handlers may change d0, d1, a0, a1 only; everything else is saved here.
        .ifndef W0BANK                  /* the bank this ROM's start is in: 0, or 1 in the dual-core cart */
        .equ    W0BANK, 0               /* (tools/build_duo.py: the render test in bank 0) */
        .endif
        .equ    CTRL0, 0x8000+W0BANK    /* CTRL0: P, window 0 = this ROM's bank 0 */
        .equ    CTRL0W, 0xA000+W0BANK   /* the same with W */
        .equ    SAVEBUF, 0xFF9C50
        .equ    SAVELEN, 2576
        .equ    STATE, 0xFFF800         /* as avp_md.s's DIRTY / XFER: nothing of the game's; its stack is above */
        .equ    SH7, STATE+0            /* the bank in slot 7 (the window bank 31 is put in for a moment) */
        .equ    MDPOK, STATE+2          /* MD+: 0 not asked yet, 1 answered "RATE", 2 not there */
        .equ    PLAYING, STATE+4        /* a screen's music plays */
        .equ    LOADED, STATE+6         /* the save is in from bank 31 */
        .equ    RAMCODE, STATE+0x40

        .text
        .global _start
_start:
        bra.w   cd_load

        .ascii  "AVPCDTAB"
        .global st_table
st_table:                               /* (group 12-14, track, how 1 repeat / 2 once); 0xFF ends */
        .fill   3*8, 1, 0xFF

| cmd 8: as avp_md.s, and the bank of slot 7 kept (bank 31 borrows that window)
        .global hook8
hook8:
        move.w  a1,d0
        andi.w  #7,d0
        add.w   d0,d0
        move.w  0xA15122,d1
        cmpi.w  #14,d0
        bne.b   1f
        move.w  d1,SH7
1:      lea     0xA130F0,a1
        adda.w  d0,a1
        rts

| cmd 47: COMM2 = 0xFFFF stop, else the music's group (the SH2's play_music patched)
        .global hook47
hook47:
        move.w  0xA15122,d0
        cmpi.w  #-1,d0
        beq.b   2f
        move.w  d0,d1
        lea     st_table(pc),a0
        bsr     find
        beq.b   9f
        tst.w   MDPOK                   /* the first music: is MD+ there? (the master SH2 waits on this command) */
        bne.b   5f
        move.l  d0,-(sp)
        jsr     RAMCODE+(r_probe-ram_code)
        move.l  (sp)+,d0
        move.w  #1,MDPOK
        cmpi.l  #0x52415445,d1          /* "RATE" */
        beq.b   5f
        move.w  #2,MDPOK
5:      cmpi.w  #1,MDPOK
        bne.b   1f
        move.w  #1,PLAYING
        andi.w  #0x03FF,d0              /* how << 8 | track -> 0x12tt (repeat) / 0x11tt (once) */
        cmpi.w  #0x0200,d0
        blo.b   3f
        andi.w  #0x00FF,d0
        ori.w   #0x1100,d0
        bra.b   4f
3:      andi.w  #0x00FF,d0
        ori.w   #0x1200,d0
4:      jsr     RAMCODE+(r_mdp-ram_code)
1:      jmp     0xFF87C2                /* answered: COMM0 = 0, no stream */
2:      tst.w   PLAYING
        beq.b   9f
        clr.w   PLAYING
        move.w  #0x1300,d0
        jsr     RAMCODE+(r_mdp-ram_code)
9:      movea.l #0xA15122,a0
        jmp     0xFF8C76

| a0 = (key, track, how) list, d1 = key. Z = 0 and d0 = how << 8 | track when found (track not 0)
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
        rts
8:      moveq   #0,d0
        rts

| command 31 wrote a byte (COMM2 = its offset, COMM8 = the byte): the same into bank 31
        .global cd_dirty
cd_dirty:
        move.w  0xA15122,d0
        cmpi.w  #SAVELEN,d0
        bhs.b   9f
        tst.w   LOADED
        bne.b   1f
        bsr     ensure                  /* (the game put the byte in the buffer before it is loaded: again) */
        move.w  0xA15122,d0
        lea     SAVEBUF,a0
        move.b  0xA15129,0(a0,d0.w)
1:      move.w  0xA15128,d1
        jsr     RAMCODE+(r_byte-ram_code)
9:      rts

| cmd 30 (a save byte to the SH2): the save from bank 31 the first time, then the game's own instruction
        .global cd_first
cd_first:
        bsr     ensure
        move.w  0xA15122,d0
        rts

ensure: tst.w   LOADED
        bne.b   9f
        move.w  #1,LOADED
        jsr     RAMCODE+(r_load-ram_code)
        tst.w   d0
        bne.b   9f
        lea     SAVEBUF,a0              /* no save: zeros in the buffer and in the bank */
        move.w  #SAVELEN/2-1,d0
2:      clr.w   (a0)+
        dbra    d0,2b
        jsr     RAMCODE+(r_init-ram_code)
9:      rts

| boot (from the game's init, after it cleared work RAM): the RAM code, MD+
        .global cd_load
cd_load:
        lea     ram_code(pc),a0
        lea     RAMCODE,a1
        move.w  #(ram_end-ram_code)/2-1,d0
1:      move.w  (a0)+,(a1)+
        dbra    d0,1b
        move.w  #7+W0BANK,SH7           /* the game starts with its bank n in window n */
        clr.w   PLAYING
        clr.w   MDPOK                   /* (asked at the first music: not here, where the master SH2 runs free -
                                           ares saw its cart read land in the probe's RV = 1, 2 Dec 2026) */
        clr.w   LOADED
        rts

| ---------------------------------------------------------------------------------------------------------
| copied to RAMCODE (position independent); each one: RV = 1 only inside, back to 0 before it returns
        .align  2
ram_code:

| MD+ there? d1 = what 0x03F7F6 / F8 read after the open ("RATE")
r_probe:
        move.b  #1,0xA15107
        move.w  #CTRL0W,0xA130F0        /* P + W: the open written as OutRun's (console, 23 Nov 2026) */
        move.w  #0xCD54,0x03F7FA
        move.w  #CTRL0,0xA130F0
        move.w  0x03F7F6,d1
        swap    d1
        move.w  0x03F7F8,d1
        move.b  #0,0xA15107
        rts

| d0 = an MD+ command: waits (~1 ms at most) while MD+ is on the last one, then CD54, 0000, the command
r_mdp:
        move.l  d2,-(sp)
        move.w  #30,d2
1:      move.b  #1,0xA15107
        move.w  0x03F7FE,d1
        move.b  #0,0xA15107
        tst.w   d1
        beq.b   2f
        moveq   #20,d1
3:      dbra    d1,3b
        dbra    d2,1b
2:      move.b  #1,0xA15107
        move.w  #CTRL0W,0xA130F0
        move.w  #0xCD54,0x03F7FA
        move.w  #0x0000,0x03F7FC
        move.w  d0,0x03F7FE
        move.w  #CTRL0,0xA130F0
        move.b  #0,0xA15107
        move.l  (sp)+,d2
        rts

| d0 = offset, d1 = the byte: into bank 31 + 0x10 + offset, the sum at 4 kept (bank 31 in window 7 for the moment)
r_byte:
        move.l  d2,-(sp)
        andi.w  #0xFF,d1
        move.b  #1,0xA15107
        move.w  #31,0xA130FE
        lea     0x380010,a1
        moveq   #0,d2
        move.b  0(a1,d0.w),d2           /* the old byte out of the sum, the new one in */
        neg.w   d2
        add.w   0x380004,d2
        add.w   d1,d2
        move.w  #CTRL0W,0xA130F0        /* W on for these two writes only */
        move.b  d1,0(a1,d0.w)
        move.w  d2,0x380004
        move.w  #CTRL0,0xA130F0
        move.w  SH7,0xA130FE
        move.b  #0,0xA15107
        move.l  (sp)+,d2
        rts

| a new save in bank 31: 'AVPS', the sum 0, 2,576 zeros
r_init:
        move.b  #1,0xA15107
        move.w  #31,0xA130FE
        lea     0x380000,a1
        move.w  #CTRL0W,0xA130F0
        move.l  #0x41565053,(a1)+
        move.w  #(0x10+SAVELEN-4)/2-1,d1
1:      clr.w   (a1)+
        dbra    d1,1b
        move.w  #CTRL0,0xA130F0
        move.w  SH7,0xA130FE
        move.b  #0,0xA15107
        rts

| the save from bank 31 into the buffer; d0 = 1 if it was there ('AVPS' and its sum right), else 0
r_load:
        move.l  d2,-(sp)
        moveq   #0,d0
        move.b  #1,0xA15107
        move.w  #31,0xA130FE
        cmpi.l  #0x41565053,0x380000
        bne.b   9f
        lea     0x380010,a0             /* the sum first: the buffer only if it is right */
        move.w  #SAVELEN-1,d1
        moveq   #0,d2
1:      move.b  (a0)+,d0
        add.w   d0,d2
        dbra    d1,1b
        moveq   #0,d0
        cmp.w   0x380004,d2
        bne.b   9f
        lea     0x380010,a0
        lea     SAVEBUF,a1
        move.w  #SAVELEN/2-1,d1
2:      move.w  (a0)+,(a1)+
        dbra    d1,2b
        moveq   #1,d0
9:      move.w  SH7,0xA130FE
        move.b  #0,0xA15107
        move.l  (sp)+,d2
        rts
        .align  2
ram_end:
