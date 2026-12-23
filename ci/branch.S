.text
.global main
main:
  .option push
  .option norvc
  .balign 4
  li a1, 1
  addi sp, sp, -16
  sw a1, 0(sp)
  lw a5, 0(sp)
  bnez a5, 1f
  .word 0x0000acea  // Skipped: cm.mva01s s1,s2 followed by an illegal halfword.
1:
  addi sp, sp, 16
  addi a0, a1, -1
  ret
  .option pop
