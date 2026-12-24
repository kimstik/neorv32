.text
.global main
main:
  .option push
  .option norvc
  .balign 4
  mv t0, sp
  li s1, 3
  li s2, 2
  li a0, 0
  li a1, 1
  addi sp, sp, -16
  sw a1, 0(sp)
  lw a5, 0(sp)
  bnez a5, 1f
  .word 0x0000acea  // Skipped: cm.mva01s s1,s2 followed by an illegal halfword.
1:
  addi sp, sp, 16
  sub t0, t0, sp
  addi a1, a1, -1
  or a0, a0, a1
  or a0, a0, t0
  ret
  .option pop
