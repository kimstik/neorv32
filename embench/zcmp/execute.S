// Each slot jumps back to t1. The padding alternates the halfword alignment of the slots.
.section .text
.macro slots padding
    .irp base, 0xb802, 0xba02, 0xbc02, 0xbe02
        .set i, 0
        .rept 64
            .2byte \base | (i << 2)
            c.jr t1
            \padding
            .set i, i + 1
        .endr
    .endr
    .irp base, 0xac22, 0xac62
        .set i, 0
        .rept 64
            .2byte \base | ((i >> 3) << 7) | ((i & 7) << 2)
            c.jr t1
            \padding
            .set i, i + 1
        .endr
    .endr
.endm

.balign 4
.global zcmp_slots
zcmp_slots: slots c.nop

// The next Zcmp instruction directly follows the jump and must not be executed.
.global zcmp_packed
zcmp_packed: slots

// Same layout as the register image in zcmp.c. Load SP last.
.macro image op, base
    .set off, 0
    .irp reg, ra, s0, s1, s2, s3, s4, s5, s6, s7, s8, s9, s10, s11, a0, a1, sp
        \op \reg, off(\base)
        .set off, off + 4
    .endr
.endm

// void execute(const void *slot, unsigned *image)
.global execute
.type execute, @function
execute:
    addi sp, sp, -64
    image sw, sp
    mv t0, sp
    la t1, .Lcapture
    mv t2, a1
    la t3, .Ltrap
    csrrw t3, mtvec, t3
    li t4, 0
    li t5, 0
    li t6, 0
    mv a2, a0
    image lw, t2
    jr a2

.balign 4
.Ltrap:
    li t4, 3
    csrr t5, mcause
    csrr t6, mepc
    la a2, .Lcapture
    csrw mepc, a2
    mret

// Distinguish a return using stale ra from one using the value in memory.
.global zcmp_stale, zcmp_return
zcmp_stale:
    li t4, 2
    j .Lcapture
zcmp_return:
    li t4, 1
.Lcapture:
    csrw mtvec, t3
    image sw, t2
    sw t4, 64(t2)
    sw t5, 68(t2)
    sw t6, 72(t2)
    mv sp, t0
    image lw, sp
    addi sp, sp, 64
    ret
.size execute, .-execute
