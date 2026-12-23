# Zcmp comparison

Run from the `zcmp/research` checkout. `research/revisions.json` pins all inputs.

| ID       | Source                                   | Purpose                                  |
|----------|------------------------------------------|------------------------------------------|
| base     | PR #1417 merge base                      | Historical control                       |
| pr1417   | Original PR head                         | Compare against base                     |
| main     | v1.14.0 preparation                      | Current control                          |
| sync     | main + PR, adapted interfaces            | Compare against main                     |
| fix      | sync + architectural boundary handling   | Isolate correctness changes              |
| opt      | sync + shared decode and sequencer       | Isolate datapath and restart changes     |
| combined | opt + combined.patch, verified tree ID   | Boundary fixes and PC reuse together     |

The last ID is a **tree**, not a commit. The patch integrates the fix with the new FSM and keeps `pc2` unchanged until the last micro-op. The two RTL branches remain independently reviewable. The comparison does not isolate PC reuse from the other integration changes.

```sh
export GITHUB_REPOSITORY=kimstik/neorv32
bash research/checkout.sh "$(jq -r .combined.sha research/revisions.json)"
git -C target write-tree
SIM=nvc bash research/probe/run.sh target out/probe
SIM=nvc bash research/probe/run.sh target out/boundary boundary
bash research/build.sh out/micro rv32imc_zicsr_zifencei_zcmp -Os research/micro.S
SIM=nvc bash research/memory/run.sh target out/lib out/micro/firmware.hex 1 0 3 100000
```

Use a fresh `target` for each checkout. The CPU-only tests need NVC or GHDL and xPack `riscv-none-elf-gcc` 15.2.0-1. For an integrated run, dispatch `zcmp-lab.yml` on `zcmp/research` with one of these profiles:

| Profile    | Programs                            | IWS/DWS                       | Optimization |
|------------|-------------------------------------|-------------------------------|--------------|
| smoke      | micro, CoreMark, Dhrystone, checks  | micro: 4 x 4; others: 0/0     | -Os          |
| grid       | CoreMark, Dhrystone                 | independent 0..3, all 16 pairs | -Os, -O3     |
| embench-Os | 19 Embench-IoT programs             | 0/0                           | -Os          |
| embench-O3 | 19 Embench-IoT programs             | 0/0                           | -O3          |

## Reading results

* `00`, `10`, `11` mean hardware/software Zcmp. Compare `00` vs `10` to isolate hardware and `10` vs `11` to isolate code generation. Non-Zcmp cores run only `00`. Vector tables use raw halfwords with the compiler extension off; they require Zcmp hardware.
* `firmware` contains one build per program/ISA/optimization, reused across revisions and wait states. `measurements/measure.csv` records the flat binary size and hash. `cycles` includes the stop acknowledgement but not the start. `fetch` and `data` count completed CPU-port transactions; data excludes both marker stores. WS=0 is synchronous RAM. Each additional wait delays that port's ACK by one clock. No caches in this path.
* A nonzero exit or missing measurement fails the job. `vectors` and `packed` use whole-test totals. They exercise 312 legal and 72 rejected encodings. For a failing image, `exit >> 8` is the one-based slot, `exit & 255` the register-image or frame word. `packed` removes padding between slots to expose stale moves after a flush. Probe logs check architectural state, exception trace, IRQ, debug and counters. Known failures on reference revisions stay visible; inspect individual jobs, not just the workflow conclusion.
* CoreMark runs one 2K performance iteration with all three algorithms and checks four CRCs. Dhrystone C 2.2 runs 32 iterations and checks final state. Embench keeps local loop counts, one warmup and scale factor 1. Its verifier must return 1; XGBoost also requires 126 correct predictions. These are short RTL comparisons, not official scores or DMIPS.
* `zcmp.yml` runs stock processor checks, original exception/IRQ/PMP tests and example sizes. Only the size builds use a 64 KiB ROM limit. `zcmp-act.yml` runs adjacent Zca, Zcb, Zcf and Zcmop tests, not Zcmp certification. See `act/README.txt`.
* `zcmp-cache.yml` uses the SoC bus, internal DMEM and external instruction memory. `off`, `i`, `id` select no caches, I-cache, or I+D. Pass 1 invalidates before entering main; pass 2 repeats startup without invalidation. Setup can warm lines before either marker. `latency` is `EXT_MEM_A_LATE`, not CPU WS. XBUS counts include fill beats and exclude internal DMEM accesses.
* `zcmp-synth.yml` maps the CPU alone with M, C and base counters. XC7 reports logic LUTs and FFs, not routed frequency. ECP5 uses out-of-context nextpnr, 85K CABGA381 speed 6, 50 MHz target. Compare seed distributions within the same tool build. Do not equate these numbers with Vivado or board timing.
