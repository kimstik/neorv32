// Link with -Wl,--wrap=main. Reserve mscratch (reset 0) for the pass number.
// Re-enter CRT to restore .data, .bss and sp without a second cache reset.
.text
.balign 32
.global __wrap_main
__wrap_main:
  addi sp, sp, -16
  sw ra, 12(sp)
  csrr t0, mscratch
  bnez t0, 1f
  fence rw,rw
  fence.i
1:
  call __real_main
  lw ra, 12(sp)
  addi sp, sp, 16
  bnez a0, 2f
  csrr t0, mscratch
  bnez t0, 2f
  csrwi mscratch, 1
  j _start
2:
  ret
