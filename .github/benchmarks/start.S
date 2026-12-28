.section .text.crt0,"ax",@progbits
.global _start
_start:
  .option push
  .option norelax
  la gp, __global_pointer$
  .option pop
  la sp, __crt0_stack_top
  la t0, fault
  csrw mtvec, t0
  la t0, __crt0_copy_data_src_begin
  la t1, __crt0_copy_data_dst_begin
  la t2, __crt0_copy_data_dst_end
1:
  beq t1, t2, 2f
  lw t3, 0(t0)
  sw t3, 0(t1)
  addi t0, t0, 4
  addi t1, t1, 4
  j 1b
2:
  la t1, __crt0_bss_start
  la t2, __crt0_bss_end
3:
  beq t1, t2, 4f
  sw zero, 0(t1)
  addi t1, t1, 4
  j 3b
4:
  call main
exit_bench:
  li t0, 0xffff0000
  sw a0, 0(t0)
  j .
.balign 4
fault:
  li t0, 0xffff0000
  csrr a0, mepc
  sw a0, 8(t0)
  csrr a0, mtval
  sw a0, 8(t0)
  csrr a0, mcause
  ori a0, a0, 256
  j exit_bench
