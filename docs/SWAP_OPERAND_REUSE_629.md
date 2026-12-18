# SWAP operand reuse | 629-ALM reference

## Decision

Keep the teammate’s reference implementation, freshly fitted at **620 ALMs** with Quartus Prime Lite 20.1.1. Reject the additional ID/EX1 operand-capture trial. It fitted at **622 ALMs**, two more than the comparable parent. Its setup slack improved by 0.514 ns and its hold slack decreased by 0.002 ns. Area is the selection priority.

The historical 629-ALM result used Quartus Prime Lite 25.1. The fresh 20.1.1 measurement provides the comparison for this experiment. The earlier local 637-ALM implementation remains on `optimization/area-655-alms` at `c5bc80bfabb406ff5cc075cd6606fdcec523c350`.

## Source and method

The fetched `origin/ereny` revision `272d6825ccf12fcf35fa86bcd17d31808e54a88a` contains the complete reference inputs under `build/area/fit25f_validonly/source`. Its source tree object is `a653e12e27b0dc67a122ef95b21d01b89b75d7bb`. The branch root is a partial project. The seven input directories were extracted from the reference tree into an isolated snapshot. The selected RTL and verification files were then checked in a separate integration snapshot before being copied onto the new local branch.

All fresh fits used Cyclone V `5CSEMA5F31C6`, the 20 ns CLK constraint, area optimization, project-default parallelism and default seed 1. Tool versions were Python 3.12.10, ModelSim 2020.1 and Quartus Prime Lite 20.1.1 Build 720. `--jobs 0` preserves project settings. A temporary `R:` alias to the repository’s `build/area` avoided Quartus path-space failures. All build data stayed on C:.

| Run | ALMs | Δ ALMs vs fresh parent | Registers | DSP | M10K | RAM bits | Setup ns | Hold ns | Decision |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| Historical 629 reference, Quartus 25.1 | 629 | — | 717 | 3 | 16 | 131,072 | 3.367 | 0.125 | Historical |
| Local 637 implementation, 20.1.1 | 637 | +17 | 749 | 3 | 16 | 131,072 | 3.492 | 0.122 | Preserved on original branch |
| `swap629_parent_01`, 20.1.1 | 620 | 0 | 717 | 3 | 16 | 131,072 | 3.601 | 0.124 | Parent |
| `swap629_reuse_01`, 20.1.1 | 622 | +2 | 715 | 3 | 16 | 131,072 | 4.115 | 0.122 | Reject |
| `swap629_integrated_03`, 20.1.1 | 620 | 0 | 717 | 3 | 16 | 131,072 | 3.601 | 0.124 | Integrate reference |
| `final_629_verify_01`, 20.1.1 | 620 | 0 | 717 | 3 | 16 | 131,072 | 3.601 | 0.124 | Confirmed |
| `final_629_verify_02`, 20.1.1 | 620 | 0 | 717 | 3 | 16 | 131,072 | 3.601 | 0.124 | Confirmed after test-input whitespace cleanup |

Setup and hold values are the minimum reported CLK slack across corners. The integrated fit reports zero unconstrained clocks. It reports 34 unconstrained input ports and 32 unconstrained output ports, and the fitter reports no exact pin locations for the 67 pins. Board-level I/O timing and pin assignment remain outside this core timing result. The final compilation reported 19 warnings, including null-range assignments, unused signals, implicit debug-port initialization and incomplete pin assignments.

## SWAP lifecycle and implementation

[EX1](../RTL/execution/ex1_stage.vhd#L70) forwards phase 0 F1 and F2 using the youngest matching producer. Readiness belongs to the selected producer. In phase 1, `swap_second` enables source A forwarding and masks the phase-0 write from the EX1 producer input. The older EX2/WB producer or the register-file value supplies the original F1. The phase-1 destination is F2. [The processor](../RTL/processor.vhd#L149) asserts that phase 0 was observed, the expected producer is present and phase 1 recovers the original forwarded value. These checks are excluded from synthesis.

The rejected trial captured `ex1_forwarded_a` into `ID/EX1.read_data1` as phase 1 was loaded. Phase 1 then used the saved value. A hold retains the field, and reset or flush invalidates the entry. The experiment changed only `RTL/execution/ex1_stage.vhd` and `RTL/processor.vhd` relative to the fresh parent. It removed the phase-1 reforward selection and added an input selection on `read_data1`. The earlier teammate trial also removed dead PC fields, so its reported 624-ALM fit represents a different trial and tool version.

The integrated [pipeline registers](../RTL/pipeline/pipeline_registers.vhd#L56) preserve reset/flush validity priority. A concurrent load may update invalid payload and controls, with reset clearing `reg_write` at ID/EX1. Valid-qualified issue and commit prevent invalid entries from causing architectural writes. The reference replaces the previous branch’s separate SWAP Temp with reforwarding. It also restores the reference’s separate B selection and pipeline update form. The original branch retains its prior forwarded-B and pipeline gating work.

## Regression

The isolated trial, integrated reference and fresh final run passed all 8 Python tests and all required ModelSim markers, including both processor benches. The final run found all 19 current markers. The integrated run also passed the directed EX1 and pipeline tests and [112 SWAP scenarios](../tb/tb_swap_reuse.vhd) covering dependent swaps, a self-swap, load-use forwarding, store data, a taken branch, 45 IRQ positions and 66 reset positions. The program includes full-width immediate values. The directed logs matched in every reported performance record.

All **132 named cases** matched the parent individually for each metric. The same records also matched the saved 637-ALM run.

| Metric | Parent | Reuse trial | Integrated reference | Δ |
|---|---:|---:|---:|---:|
| Cycles | 16,118 | 16,118 | 16,118 | 0 |
| Stalls | 7,263 | 7,263 | 7,263 | 0 |
| Hazards | 7,003 | 7,003 | 7,003 | 0 |
| Holds | 2,265 | 2,265 | 2,265 | 0 |
| Flushes | 1,020 | 1,020 | 1,020 | 0 |

## Reproduction and cleanup

The runs used the prepared-snapshot API described in AGENTS.md Section 5. The original verification module had 18 markers, so the parent and trial used `m.MARKERS=m.MARKERS[:-2]` to select the 16 markers present in their original simulation script. With the updated module, the equivalent commands use `[:16]`. Run them against fresh copies of the named snapshots to preserve the recorded outputs.

```powershell
python -c "from pathlib import Path; import verification.measure_area as m; m.MARKERS=m.MARKERS[:16]; m.measure(Path('R:/swap629_parent_01'),0)"
python -c "from pathlib import Path; import verification.measure_area as m; m.MARKERS=m.MARKERS[:16]; m.measure(Path('R:/swap629_reuse_01'),0,'swap629_parent_01')"
```

The integration run used its own updated `verification/measure_area.py` and `measure(Path('R:/swap629_integrated_03'), 0, 'swap629_parent_01')`. The final run copied the working tree with `snapshot(Path.cwd(), Path('R:/final_629_verify_02'))` and called `measure(Path('R:/final_629_verify_02'), 0, 'swap629_parent_01')`. Fresh labels are required for repeat runs. For a new fit of the selected working tree, use `python verification/measure_area.py new_label --jobs 0` and compare the resulting per-case records with the reference.

The local `build/area/swap629_parent_01`, `swap629_reuse_01`, `swap629_integrated_03` `final_629_verify_01` and `final_629_verify_02` folders contain manifests, logs, metrics and fit reports. The rejected trial’s Quartus and simulator databases were removed. Its source and reports remain available locally for inspection. No build artifacts are included in the project changes.
