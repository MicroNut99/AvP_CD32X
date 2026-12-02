! AvP CD32X renderer test - SH2 inner loops (run from SDRAM). After BlakeStone32X src/r_asm.s.
! Light tables point at the middle of a table rotated by 128, so a sign-extended texel byte indexes them.
        .section .sdata
        .align  4
!-----------------------------------------------------------------------
! void R_ColAsm(uint8_t *dst, int count, int32_t frac, int32_t step,
!               const uint8_t *src, const uint8_t *sh, int pitch);
! One wall column of a 128-texel texture, top to bottom, two pixels per loop.
!-----------------------------------------------------------------------
        .global _R_ColAsm
_R_ColAsm:
        mov.l   r8,@-r15
        mov.l   r9,@-r15
        mov.l   @(8,r15),r1             /* src */
        mov.l   @(12,r15),r2            /* sh */
        mov.l   @(16,r15),r3            /* pitch */
        mov     r5,r0
        tst     #1,r0
        bt      2f
        mov     r6,r0
        add     r7,r6
        shlr16  r0
        and     #127,r0
        mov.b   @(r0,r1),r0
        mov.b   @(r0,r2),r0
        mov.b   r0,@r4
        add     r3,r4
2:
        shlr    r5
        tst     r5,r5
        bt      9f
1:
        mov     r6,r0
        add     r7,r6
        shlr16  r0
        and     #127,r0
        mov.b   @(r0,r1),r8
        mov     r6,r0
        add     r7,r6
        shlr16  r0
        and     #127,r0
        mov.b   @(r0,r1),r9
        mov     r8,r0
        mov.b   @(r0,r2),r8
        mov     r9,r0
        mov.b   @(r0,r2),r9
        mov.b   r8,@r4
        add     r3,r4
        mov.b   r9,@r4
        dt      r5
        bf/s    1b
        add     r3,r4
9:
        mov.l   @r15+,r9
        rts
        mov.l   @r15+,r8

!-----------------------------------------------------------------------
! void R_SpanAsm(uint8_t *c, uint8_t *f, int n, int32_t fx, int32_t fy, int32_t sx, int32_t sy,
!                const uint8_t *const *cellflat, const uint8_t *sh);
! One row of ceiling (c, left to right) and floor (f), n pixels. fx, fy: 16.16 cells. A pixel: the cell's
! interleaved (ceiling, floor) texture from cellflat[(fy>>10 & 0xFC0) | (fx>>16 & 63)], the texel at
! ((fy>>2) & 0x3F80) | ((fx>>9) & 0x7F), two bytes each; both through the row's light table.
! r4 c, r5 f, r6 n, r7 fx, stack: fy, sx, sy, cellflat, sh
! R_SpanAsm2: the same, but one texel for two pixels, written as one 16-bit word (c, f even; n = texels)
!-----------------------------------------------------------------------
        .align  4
        .global _R_SpanAsm
_R_SpanAsm:
        mov.l   r8,@-r15
        mov.l   r9,@-r15
        mov.l   r10,@-r15
        mov.l   r11,@-r15
        mov.l   r12,@-r15
        mov.l   r13,@-r15
        mov.l   r14,@-r15
        mov.l   @(28,r15),r8            /* fy */
        mov.l   @(32,r15),r9            /* sx */
        mov.l   @(36,r15),r10           /* sy */
        mov.l   @(40,r15),r11           /* cellflat */
        mov.l   @(44,r15),r12           /* sh */
        mov.w   .Lm3f80,r13
        mov.w   .Lm0fc0,r14
1:
        mov     r7,r0                   /* the cell */
        shlr16  r0
        and     #63,r0
        mov     r0,r1
        mov     r8,r0
        shlr8   r0
        shlr2   r0
        and     r14,r0
        or      r1,r0
        shll2   r0
        mov.l   @(r0,r11),r2            /* its (ceiling, floor) texture */
        mov     r8,r0                   /* the texel */
        shlr2   r0
        and     r13,r0
        mov     r0,r1
        mov     r7,r0
        shlr8   r0
        shlr    r0
        and     #127,r0
        or      r1,r0
        add     r0,r0
        mov.b   @(r0,r2),r1             /* ceiling */
        add     #1,r0
        mov.b   @(r0,r2),r3             /* floor */
        mov     r1,r0
        mov.b   @(r0,r12),r1
        mov     r3,r0
        mov.b   @(r0,r12),r3
        add     r9,r7
        add     r10,r8
        mov.b   r1,@r4
        add     #1,r4
        mov.b   r3,@r5
        dt      r6
        bf/s    1b
        add     #1,r5
        mov.l   @r15+,r14
        mov.l   @r15+,r13
        mov.l   @r15+,r12
        mov.l   @r15+,r11
        mov.l   @r15+,r10
        mov.l   @r15+,r9
        rts
        mov.l   @r15+,r8
        .align  4
        .global _R_SpanAsm2
_R_SpanAsm2:
        mov.l   r8,@-r15
        mov.l   r9,@-r15
        mov.l   r10,@-r15
        mov.l   r11,@-r15
        mov.l   r12,@-r15
        mov.l   r13,@-r15
        mov.l   r14,@-r15
        mov.l   @(28,r15),r8            /* fy */
        mov.l   @(32,r15),r9            /* sx */
        mov.l   @(36,r15),r10           /* sy */
        mov.l   @(40,r15),r11           /* cellflat */
        mov.l   @(44,r15),r12           /* sh */
        mov.w   .Lm3f80,r13
        mov.w   .Lm0fc0,r14
1:
        mov     r7,r0                   /* the cell */
        shlr16  r0
        and     #63,r0
        mov     r0,r1
        mov     r8,r0
        shlr8   r0
        shlr2   r0
        and     r14,r0
        or      r1,r0
        shll2   r0
        mov.l   @(r0,r11),r2            /* its (ceiling, floor) texture */
        mov     r8,r0                   /* the texel */
        shlr2   r0
        and     r13,r0
        mov     r0,r1
        mov     r7,r0
        shlr8   r0
        shlr    r0
        and     #127,r0
        or      r1,r0
        add     r0,r0
        mov.b   @(r0,r2),r1             /* ceiling */
        add     #1,r0
        mov.b   @(r0,r2),r3             /* floor */
        mov     r1,r0
        mov.b   @(r0,r12),r1
        mov     r3,r0
        mov.b   @(r0,r12),r3
        add     r9,r7
        add     r10,r8
        extu.b  r1,r1                   /* the texel twice: one 16-bit write, two pixels */
        mov     r1,r0
        shll8   r0
        or      r0,r1
        extu.b  r3,r3
        mov     r3,r0
        shll8   r0
        or      r0,r3
        mov.w   r1,@r4
        add     #2,r4
        mov.w   r3,@r5
        dt      r6
        bf/s    1b
        add     #2,r5
        mov.l   @r15+,r14
        mov.l   @r15+,r13
        mov.l   @r15+,r12
        mov.l   @r15+,r11
        mov.l   @r15+,r10
        mov.l   @r15+,r9
        rts
        mov.l   @r15+,r8
        .align  1
.Lm3f80: .word  0x3F80
.Lm0fc0: .word  0x0FC0
