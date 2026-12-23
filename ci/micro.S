.text
.global main
main:
  li t0, 0xffff0000
  li t1, 1
  li t2, 32
  li a0, 9
  li a1, 11
  mv t3, ra
  mv t4, sp
  sw t1, 4(t0)
1:
  call frame
  addi t2, t2, -1
  bnez t2, 1b
  la t5, literal
  lw t5, 0(t5)
  sw zero, 4(t0)
  mv ra, t3
  addi a0, a0, -9
  sub t4, sp, t4
  or a0, a0, t4
  li t6, 0xc001cafe
  xor t5, t5, t6
  or a0, a0, t5
  addi a1, a1, -11
  or a0, a0, a1
  ret
frame:
#ifdef __riscv_zcmp
  cm.push {ra,s0-s1},-16
  cm.mvsa01 s0,s1
  cm.mva01s s0,s1
  cm.popret {ra,s0-s1},16
#else
  addi sp, sp, -16
  sw ra, 4(sp)
  sw s0, 8(sp)
  sw s1, 12(sp)
  mv s0, a0
  mv s1, a1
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
