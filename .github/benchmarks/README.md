# CPU benchmarks

The **CPU benchmarks** workflow compares the PR base and head, or the previous and current push, with `revisions.json`. Manual runs accept full commit SHAs and default to the repository's default branch and selected ref. The workflow checkout supplies the same ports, linker script and testbenches to all targets.

| Profile    | Measurements                                                           |
|------------|------------------------------------------------------------------------|
| overview   | smoke, cache, size and synth on pushes and pull requests                |
| smoke      | 32 stack frames at all 16 I/D wait-state pairs, CoreMark and Dhrystone at 0/0, `-Os` |
| grid       | CoreMark and Dhrystone at all 16 I/D pairs, `-Os` and `-O3`             |
| embench-Os | 19 Embench-IoT programs at 0/0, `-Os`                                  |
| embench-O3 | 19 Embench-IoT programs at 0/0, `-O3`                                  |
| cache      | Two passes with caches off, I only and I+D, XBUS latency 1, 2 and 3   |
| size       | Four examples, two ISA variants and both optimizations, 64 KiB ROM    |
| synth      | CPU logic LUTs and FFs on XC7 and ECP5, ECP5 timing over five seeds   |

Download `benchmarks` for the complete CSV files. `hw` and `sw` indicate Zcmp in the CPU and firmware. Compare `00` with `10` for hardware cost and `10` with `11` for code generation. The CPU interface determines which modes run. Example sizes cover both ISAs independently of hardware support.

* `measure.csv`: cycles from start acknowledgement through stop acknowledgement. Fetch and data count completed CPU-port transactions excluding marker writes. WS=0 is synchronous RAM. Each wait state adds one cycle on that port. CoreMark checks four CRCs after one 2K iteration; Dhrystone checks final state after 32 iterations. Embench uses one warmup and scale factor 1.
* `cache.csv`: the SoC uses internal DMEM and external instruction memory. Pass 1 invalidates caches before `main`; pass 2 repeats startup without invalidation. Startup can warm lines before either marker. `latency` is `EXT_MEM_A_LATE`. XBUS counts include fill beats.
* `synth.csv` and `seeds.csv`: RV32IMC with base counters. ECP5 uses out-of-context nextpnr, 85K CABGA381 speed 6, 50 MHz target. `cells.csv` lists mapped primitives.

Add a named commit SHA to `revisions.json` for a historical reference. `pre1417` is the original merge base. Derived references apply a patch to a preceding entry and verify the resulting Git tree. `early` selects synthesis with Zcmp enabled.

Each distinct configuration runs once per set of input trees. CPU and synthesis use `rtl`, XBUS adds `sim`, and example sizes use `sw`. The cache key includes the corresponding bench, firmware dependencies and tool versions. A miss schedules a fresh measurement. Failed jobs publish diagnostics and leave the report incomplete.
