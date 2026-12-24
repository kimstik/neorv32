.text
.global main
main:
  li t0, 0xf0000000
  li t1, 1
  li t2, 32
  li a0, 9
  li a1, 11
  mv t3, ra
  mv t4, sp
  li t5, 0
  li s0, 17
  li s1, 23
  sw t1, 4(t0)
1:
  call frame
  bne sp, t4, fail
  li t6, 17
  bne s0, t6, fail
  li t6, 23
  bne s1, t6, fail
  li t6, 9
  bne a0, t6, fail
  li t6, 11
  bne a1, t6, fail
  addi t2, t2, -1
  bnez t2, 1b
  la t6, literal
  lw t6, 0(t6)
  sw zero, 4(t0)
  li t1, 0xc001cafe
  bne t6, t1, fail
  addi a0, t5, -32
  jr t3
fail:
  li a0, 1
  jr t3

frame:
#ifdef __riscv_zcmp
  cm.push {ra,s0-s1},-16
#else
  addi sp, sp, -16
  sw ra, 4(sp)
  sw s0, 8(sp)
  sw s1, 12(sp)
#endif
  // Check the actual frame, not just the push/pop round trip.
  addi t6, t4, -16
  bne sp, t6, fail
  lw t6, 4(sp)
  bne ra, t6, fail
  lw t6, 8(sp)
  bne s0, t6, fail
  lw t6, 12(sp)
  bne s1, t6, fail
#ifdef __riscv_zcmp
  cm.mvsa01 s0,s1
#else
  mv s0, a0
  mv s1, a1
#endif
  bne s0, a0, fail
  bne s1, a1, fail
  addi t5, t5, 1
  la ra, fail
  li a0, 0
  li a1, 0
#ifdef __riscv_zcmp
  cm.mva01s s0,s1
  cm.popret {ra,s0-s1},16
#else
  mv a0, s0
  mv a1, s1
  lw ra, 4(sp)
  lw s0, 8(sp)
  lw s1, 12(sp)
  addi sp, sp, 16
  ret
#endif

.section .rodata
.balign 32
literal: .word 0xc001cafe
