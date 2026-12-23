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
  addi t2, t2, -1
  bnez t2, 1b
  la t6, literal
  lw t6, 0(t6)
  sw zero, 4(t0)
  li t1, 0xc001cafe
  bne t6, t1, fail
  addi t5, t5, -32
  bnez t5, fail
  addi s0, s0, -17
  addi s1, s1, -23
  addi a0, a0, -9
  addi a1, a1, -11
  or a0, a0, a1
  or a0, a0, s0
  or a0, a0, s1
  jr t3
fail:
  li a0, 1
  jr t3

frame:
#ifdef __riscv_zcmp
  cm.push {ra,s0-s1},-16
  cm.mvsa01 s0,s1
#else
  addi sp, sp, -16
  sw ra, 12(sp)
  sw s0, 8(sp)
  sw s1, 4(sp)
  mv s0, a0
  mv s1, a1
#endif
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
  lw ra, 12(sp)
  lw s0, 8(sp)
  lw s1, 4(sp)
  addi sp, sp, 16
  ret
#endif

.section .rodata
.balign 32
literal: .word 0xc001cafe
