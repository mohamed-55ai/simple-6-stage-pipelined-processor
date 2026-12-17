# Stack-pointer step sharing | 17 December 2026

## Decision

Keep the shared stack-pointer step unit. It saves 4 full-design ALMs versus the fresh 676-ALM baseline, preserves all measured cycle counters and improves both constrained CLK slacks. Two fitter passes on the candidate produced the same 672-ALM count. The final full Quartus flow completed successfully on the second pass.

## Baseline and method

Branch `optimization/area-reduction`, parent revision `94ec826a3379613164be0e63e7128bca9e4ad92d`. Python 3.12.10, ModelSim 2020.1 and Quartus Prime Lite 20.1.1 Build 720 targeted Cyclone V `5CSEMA5F31C6` with the existing 20 ns CLK constraint. `OPTIMIZATION_TECHNIQUE AREA` remained enabled. Project-default parallelism was used (`--jobs 0`); the fitter used seed 1. The baseline snapshot's 28 RTL/QSF/SDC/MIF hashes matched the checkout. The candidate used a separate `stackstep_01` snapshot and compared all performance cases against `baseline_20261216`. All 68 non-generated files across the seven measurement input directories matched the tested candidate snapshot after integration, including benches, scripts, model, assembler and Quartus inputs.

ModelSim's work library and waveform files were directed to top-level `work/` and `regression/` directories in the snapshot. Quartus ran through a temporary drive-letter alias because its 20.1 project flow rejected the workspace path containing spaces. These changes affected output paths only. The final tracked simulation script retains the same paths used by the passing candidate snapshot.

The baseline was measured with `python verification/measure_area.py baseline_20261216 --jobs 0`. The candidate used the isolated snapshot and `measure_area.measure(candidate_folder, 0, "baseline_20261216")`; the resumed full Quartus flow was `quartus_sh --flow compile processor` from the mapped candidate project directory. Both used project-default parallelism and seed 1.

## Full processor results

| Trial | Parent | Change | ALMs | Δ ALMs | Registers | DSPs | RAM blocks | RAM bits | Setup ns | Hold ns | Decision |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `baseline_20261216` | `94ec826a` | Fresh parent | 676 | 0 | 750 | 3 | 16 | 131,072 | 3.125 | 0.123 | Reference |
| `stackstep_01` | `baseline_20261216` | Shared ±1 step unit | 672 | -4 | 750 | 3 | 16 | 131,072 | 3.194 | 0.151 | Keep |

The candidate saves 0.59% of the baseline ALMs. Setup slack improves by 0.069 ns and hold slack by 0.028 ns. Both remain positive. No maximum-frequency claim is made from these slack values.

## Change and correctness

`stack_control` now computes one 32-bit step result. Its operand is `0x00000001` for increment and `0xFFFFFFFF` for decrement. The same result drives the SP update and the selected `SP+1` memory address. This relies on the existing architectural pairing: POP/RET/RTI select `SP+1` and increment; PUSH/CALL and interrupt frame writes select SP and decrement. The decoder and interrupt controller were checked for those pairings.

The Python suite passed 8 tests. All 15 required ModelSim markers passed, including both processor benches; the new `tb_stack_control_area` also passed checks for reset, increment/decrement, page crossing, interrupt decrement and 32-bit wraparound. The Member 4 test also checks the POP stack address. All 132 performance cases matched individually against the baseline.

| Counter | Baseline | Candidate | Δ |
|---|---:|---:|---:|
| Cycles | 16,118 | 16,118 | 0 |
| Stalls | 7,263 | 7,263 | 0 |
| Hazards | 7,003 | 7,003 | 0 |
| Holds | 2,265 | 2,265 | 0 |
| Flushes | 1,020 | 1,020 | 0 |

## Artifacts and limitations

- Snapshot reports and logs: `build/area/baseline_20261216/` and `build/area/stackstep_01/`.
- The fresh candidate Fitter and Timing Analyzer summaries, successful flow log and `processor.sof` are under `build/area/stackstep_01/`.
- Quartus Lite 16.1.0.196 was not installed; these results use 20.1.1.720. The successful full compile reported 18 warnings with the same warning set as baseline, including incomplete I/O assignments, unused signals, ignored null-range assignments and the default processor-count warning. Exact pin locations are missing for all 67 pins, so external I/O timing remains incomplete.

## Files and next experiment

The integrated change is in `RTL/memory/stack_control.vhd`, with focused coverage in `tb/tb_stack_control_area.vhd` and an added POP-address assertion in `tb/tb_member4_opt_b.vhd`. `sim/run_all_available.do` includes the new bench. Follow-on area trials from this 672-ALM parent, including the frame/vector mux experiment, are recorded in [the RTL area audit](RTL_AREA_AUDIT.md).
