# Logic-only datapath on Cyclone V | 18 December 2026

The [next round](RF_ALU_LOGIC_TRIALS.md) reduced utilization to **751 ALMs**. This earlier fit used **796 ALMs**, 246 above the 550 target. All 16 M10Ks implement the 4096 Ã— 32 unified memory. No DSP or MLAB memory is used. The six stages, ISA, register width, EX1 read timing and clock constraint are unchanged.

## Full processor fits

The local branch optimization/no-dsp-mlab-550 starts at 7262456128ea5ac859b2ac94c0c09209911f931a from optimization/area-reduction. The original untracked guide and review documents were outside the build inputs. Quartus Prime Lite 20.1.1 Build 720 targeted 5CSEMA5F31C6 with a 20 ns clock, default seed, default parallelism and programs/integration.mif. Every row has 131072 block RAM bits and 16 M10Ks. Slack is the minimum reported CLK slack in ns.

| Run | Parent | Change | ALMs | Delta | Registers | DSP | MLAB bits | Setup | Hold |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| base01 | original | Fresh baseline | 587 | 0 | 653 | 3 | 512 | 2.537 | 0.122 |
| barrel | base01 | Shared logic shifter | 666 | +79 | 653 | 0 | 512 | 6.646 | 0.122 |
| logic | barrel | Indexed flip-flop bank, explicit M10K main RAM | 804 | +138 | 901 | 0 | 0 | 5.477 | 0.123 |
| onehot | logic | Decode read addresses once per port | 796 | -8 | 901 | 0 | 0 | 5.034 | 0.132 |
| passb | logic | Route stores and OUT through ALU PASS_B | 807 | +3 | 901 | 0 | 0 | 5.215 | 0.128 |

The [ALU](../RTL/execution/alu.vhd) reverses the input and output for SHR. Shifting by n minus one exposes the outgoing bit for counts 1 through 32. Zero and larger counts use separate paths. The [register file](../RTL/decode/register_file.vhd) shares 256 resettable flip-flops between both asynchronous read ports. Each port ORs only the matching word. The measured saving against indexed reads is small and could vary with placement. The alternative PASS_B path increased area and was excluded.

The [fitter report](../build/area/onehot/build/processor/processor.fit.rpt) estimates 189.8 direct ALMs for the register file and 148.9 for the ALU. These are packing estimates. The remaining 246 ALMs exceed either block alone. Further experiments should address both the source selection network and execution logic while measuring the full design.

## Verification and reproduction

Python 3.13.7 passed 8 tests. ModelSim Starter 2020.1 passed all 21 required markers across 12 top-level benches, including 6720 ALU vectors, 2048 register-file cases and 110592 forwarding cases. All 132 program cases matched individually across every run. Totals were 16118 cycles, 7263 stalls, 7003 hazards, 2265 holds and 1020 flushes. See the [simulation log](../build/area/onehot/simulation.log) and [timing summary](../build/area/onehot/build/processor/processor.sta.summary).

Run from this worktree with the original baseline log present. Use a fresh label each time.

~~~powershell
$env:Path = "D:\quartus\quartus\bin64;D:\quartus\modelsim_ase\win32aloem;" + $env:Path
python verification/measure_area.py repeat_logic_01 --jobs 0 --compare base01
~~~

For a clean checkout without local logs, omit --compare base01 to build independently. The first two snapshots used Lite via quartus_sh --flow compile processor after Standard failed licensing. Their successful logs are lite.log. Other runs use quartus.log. The resource checker was extended after the onehot snapshot and its metrics parser was run on all five reports. All selected RTL, QSF, SDC and MIF hashes match the snapshot.

The selected build completed with zero errors and 18 warnings. All 67 pins lack exact locations. Board I/O timing, hardware operation and course-version Quartus Lite 16.1 results remain unverified.
