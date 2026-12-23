Zcmp and the RISC-V Architectural Certification Tests (ACT4)

The stock riscv-act job does not test Zcmp. The sample log in riscv-act/README.md
lists 26 Zca, 11 Zcb, 4 Zcf and 8 Zcmop files. Zcmop is a different extension.
Keep those regressions separate from the directed Zcmp tests in research/.

Two upstream prerequisites are missing:

* Both riscv-act/riscv-arch-test at b9a9a0fe4741 (main and sync) and act4 at
  90e19f04eaf6 lack testplans/Zcmp.csv. All five mappings in
  coverpoints/norm/Zcmp.yaml are TODOs, not tests. EXTENSIONS=Zcmp only
  filters available tests. The proposed generator (#1535) closed unmerged.
  https://github.com/riscv/riscv-arch-test/issues/1260
* ACT4's framework/src/act/config.py and .github/workflows/riscv-act.yml
  require Sail 0.17.1. Its model/core/extensions.sail has no Ext_Zcmp, so
  Sail cannot generate the expected results for the self-checking ELFs.
  https://github.com/riscv/sail-riscv/pull/730

Once both land, align the submodule and Sail versions. On a Zcmp-capable core,
set RISCV_ISA_Zcmp => true alongside RISCV_ISA_C in riscv-act/riscv_act_tb.vhd,
add Zcmp to implemented_extensions in riscv-act/config/neorv32.yaml and enable
it in riscv-act/config/sail.json. With the port prerequisites and a clean work
directory, the current ACT4 interface for a focused run is:

  make -C riscv-act setup
  make -C riscv-act/riscv-arch-test elfs CONFIG_FILES=../config/test_config.yaml EXTENSIONS=Zcmp
  make -C riscv-act sim run

Check riscv-act/riscv-arch-test/work/neorv32/summary.log for passing Zcmp
cases covering cm.push, cm.pop, cm.popret, cm.popretz, cm.mvsa01 and cm.mva01s.
An empty selection or an unrelated passing suite is not Zcmp coverage.
