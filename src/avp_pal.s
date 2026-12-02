! avp_pal.s - the black dots in AvP 32X's pictures (Tzar's ROM): its SH2 code writes the 32X palette while the
! picture is being drawn. The 32X takes a palette write only while PEN = 1 (blanking) and "when PEN goes 1 -> 0 the
! written value is not guaranteed" (Sega's 32X hardware manual): entries were lost - black dots, wrong tints
! (console capture of P224 against the file's own pixels, 2 Dec 2026).
!
! The fix (tools/build_cd32x.py --mdp patches it in):
!  - every palette writer writes the copy the game already keeps for its fades, 0x6025D18 (256 words), instead of
!    the palette: the picture loaders (0x2005B98, 0x2006BCC), the start-up ramp (0x200C814), the start-up clear
!    (0x2004E5C) - each by its literal - and the fade (0x200C088: its own second store lands on the copy);
!  - the frame swaps (0x2004D0C, 0x2004E74, 0x2004EBC/0x2004ED0, 0x2004EF4) wait for the new frame as before -
!    that is the start of the vertical blank - and then commit: the copy into the palette, each entry read back
!    and written again until it holds.
! Placed at Tzar's bank 0 + 0x70000 (SH2 0x02070000, free). Registers: as each original spot leaves them.

        .text
        .align  2
        .global _pal_base
_pal_base:

! commit: copy -> palette, entries that differ only, each until it holds; all registers kept but r0
commit:
        mov.l   r1,@-r15
        mov.l   r2,@-r15
        mov.l   r3,@-r15
        mov.l   r4,@-r15
        mov.l   r5,@-r15
        mov.l   .Lshadow,r1
        mov.l   .Lcram,r2
        mov.w   .L256,r3
1:      mov.w   @r1+,r0
        mov     #8,r5                   /* (at most 8 tries an entry) */
2:      mov.w   @r2,r4
        cmp/eq  r0,r4
        bt      3f
        dt      r5
        bt      3f
        bra     2b
        mov.w   r0,@r2
3:      dt      r3
        bf/s    1b
        add     #2,r2
        mov.l   @r15+,r5
        mov.l   @r15+,r4
        mov.l   @r15+,r3
        mov.l   @r15+,r2
        rts
        mov.l   @r15+,r1

! S1: 0x2004D5E-0x2004D71 (r0 = r8 = the FS copy, r9 = FBCR, r10 = the FS copy's address, r13 = 1 after), back
! to 0x2004D72. Entered from 0x2004D5C and from 0x2004DB4 (bra 0x2004D5E, the second swap that clears both buffers)
        .align  2
        .global _s1
_s1:
        xor     #1,r0
        mov.w   r0,@r9
        mov.w   @r10,r8
        extu.w  r8,r8
1:      mov.w   @r9,r0
        and     #1,r0
        cmp/eq  r0,r8
        bt      1b
        mov     #1,r13
        sts.l   pr,@-r15
        bsr     commit
        nop
        lds.l   @r15+,pr
        mov.w   @r9,r0                  /* r0 as the wait left it: the FS bit */
        and     #1,r0
        mov.l   .Lb1,r1                 /* (r1: set again at 0x2004D72) */
        jmp     @r1
        nop

! S2: 0x2004E98-0x2004EAF (r7 = the FS to write, r3 = the FS copy), returns to 0x2004E74's caller
        .align  2
        .global _s2
_s2:
        mov.l   .Lfbcr,r2
        mov.w   r7,@r2
        mov.w   @r3,r1
        extu.w  r1,r1
1:      mov.w   @r2,r0
        and     #1,r0
        cmp/eq  r1,r0
        bt      1b
        sts.l   pr,@-r15
        bsr     commit
        nop
        lds.l   @r15+,pr
        mov     r1,r0                   /* r0 = the new FS: 0x2004E74 returns it */
        xor     #1,r0
        rts
        mov.w   r0,@r3

! S3: 0x2004ECE-0x2004ED7 (the wait for the last swap; r1 = the FS value waited on), then mov.w r7,@r6 /
! mov r1,r7 as there, back to 0x2004EDC
        .align  2
        .global _s3
_s3:
        mov.l   .Lfbcr,r2
1:      mov.w   @r2,r0
        and     #1,r0
        cmp/eq  r1,r0
        bt      1b
        sts.l   pr,@-r15
        bsr     commit
        nop
        lds.l   @r15+,pr
        mov.w   r7,@r6
        mov     r1,r7
        mov.w   @r2,r0                  /* r0 as the wait left it: the FS bit (0x2004EBC returns with it) */
        and     #1,r0
        mov.l   .Lb3,r2                 /* (r2: not read from 0x2004EDC on) */
        jmp     @r2
        nop

! S4: 0x2004F06-0x2004F0F (the same wait in 0x2004EF4), back to 0x2004F10
        .align  2
        .global _s4
_s4:
        mov.l   .Lfbcr,r2
1:      mov.w   @r2,r0
        and     #1,r0
        cmp/eq  r1,r0
        bt      1b
        sts.l   pr,@-r15
        bsr     commit
        nop
        lds.l   @r15+,pr
        mov.l   .Lb4,r0
        jmp     @r0
        nop

        .align  2
.Lshadow: .long 0x06025D18
.Lcram:   .long 0x20004200
.Lfbcr:   .long 0x2000410A
.Lb1:     .long 0x02004D72
.Lb3:     .long 0x02004EDC
.Lb4:     .long 0x02004F10
.L256:    .word 256
