# Full-design area reduction: 676 to 641 ALMs

## Decision

Keep the four verified RTL optimizations in [stack_control.vhd](../RTL/memory/stack_control.vhd#L55), [mem_stage.vhd](../RTL/memory/mem_stage.vhd#L190), [ex1_stage.vhd](../RTL/execution/ex1_stage.vhd#L117) and [alu.vhd](../RTL/execution/alu.vhd#L44). They reduce the fitted design from 676 to 641 ALMs, a net saving of 35 ALMs (5.18%). The final design has 749 registers, 3 DSPs and 16 M10Ks holding 131,072 bits. Every one of the 132 named performance cases matches exactly.

## Baseline and method

The fresh 676-ALM baseline is snapshot `baseline_20261216`, measured from revision `94ec826a3379613164be0e63e7128bca9e4ad92d`. The current branch is `optimization/area-655-alms`; the accepted 655-ALM parent is commit `0e6b6a1acebe54dbdb16b3da71326d23c7180ffe`. Candidate snapshots form a measured parent chain: `baseline_20261216` → `stackstep_01` → `rank2_lddata_01` → `data_ex1_swap_01` → `shift_w2_iso_03`.

All runs targeted Cyclone V `5CSEMA5F31C6`, with the existing 20 ns CLK constraint, seed 1 and project-default parallelism (`--jobs 0`). Tools were Python 3.12.10, ModelSim 2020.1 and Quartus Prime Lite 20.1.1 Build 720. Quartus Lite 16.1.0.196 was unavailable. Each child changed only its own optimization RTL; the saved manifests identify those source deltas. The stack, MEM and EX1 comparisons used the prepared-snapshot API `measure(candidate, 0, parent_label)` from `verification.measure_area`. The final W2 run used a fresh `shift_w2_iso_03` snapshot and `measure(candidate, 0, "data_ex1_swap_01")`, with Quartus invoked through an `R:` alias mapped to `build/area` on C: because Quartus rejected the workspace path containing spaces. The alias and process PATH change affected only the tool invocation. TEMP/TMP and all build/scratch data remained on C:.

The `stackstep_01` run completed after resuming Quartus when earlier attempts ran out of disk while writing the SOF. The successful resumed log, Fitter and STA reports are retained. The final W2 result is `build/area/shift_w2_iso_03`; its seven measured input directories were hash-checked against the integrated checkout.

## Accepted RTL changes and safety

### Shared stack-pointer step: 676 → 672 ALMs

In [stack_control.vhd](../RTL/memory/stack_control.vhd#L32), two independent 32-bit values, `sp_plus_1` and `sp_minus_1`, became direction `sp_step_up` and one result `sp_step`. [Lines 58–65](../RTL/memory/stack_control.vhd#L58) choose an add operand of `0x00000001` for increment or `0xFFFFFFFF` for decrement. The shared result feeds the selected SP update at [lines 75–79](../RTL/memory/stack_control.vhd#L75) and the low 12 bits of the selected `SP+1` memory address at [line 92](../RTL/memory/stack_control.vhd#L92).

This relies on existing control pairings: POP/RET/RTI read `SP+1` and increment, while PUSH/CALL and interrupt-frame writes use SP and decrement. Architectural SP remains 32 bits and the RAM address remains 12 bits. Tests cover reset, both directions, page crossing, interrupt decrement, wraparound and the POP pre-read address.

### Remove MEM load-data valid/kill gating: 672 → 660 ALMs

In [mem_stage.vhd](../RTL/memory/mem_stage.vhd#L190), the process that zeroed `ld_data_int` for invalid or killed entries was replaced with direct I/O-versus-memory data selection at [line 196](../RTL/memory/mem_stage.vhd#L196). `mem_done_int` still requires reset inactive, `mem_valid`, no older kill, no memory stall and a non-interrupt entry at lines 190–193; `wb_valid_int` remains driven by that result. Register writes and RET/RTI/HALT control effects remain validity-gated at lines 176–180. Empty or killed entries can carry an arbitrary internal load-data payload, but it cannot commit architecturally. Memory requests, synchronous latency, stalls and commit priority are unchanged.

### Remove SWAP temporary-valid gating from the EX1 data mux: 660 → 655 ALMs

In [ex1_stage.vhd](../RTL/execution/ex1_stage.vhd#L117), `temp_valid_i` was removed from the 32-bit SWAP ALU-A selection at lines 120–122. SWAP phase 1 follows a fired phase-0 capture; `temp_valid_i` still gates `operands_ready` at lines 137–138, and the processor asserts that `ex1_fire` implies readiness at [processor.vhd line 152](../RTL/processor.vhd#L152). Thus an invalid temporary value cannot advance as a committing instruction. Store data remains on forwarded operand B.

### Isolate the W2 shift count from the Operand-B mux: 655 → 641 ALMs

The decoder remains unchanged: SHL/SHR select W2 as their count source and retain their existing flag controls. In [ex1_stage.vhd line 131](../RTL/execution/ex1_stage.vhd#L131), W2 now feeds a separate ALU shift-count input. The existing RF_B/EX1/EX2/WB/W2 Operand-B mux at lines 124–130 remains in place for arithmetic, logic and other operations.

In [alu.vhd](../RTL/execution/alu.vhd#L44), the new 32-bit `shift_amount` input drives shift zero detection, the greater-than-32 test and index extraction at [lines 74–94](../RTL/execution/alu.vhd#L74). Non-shift operations continue to consume `operand_b`. Keeping all W2 bits prevents large values from aliasing to a legal count through their low five bits.

For count zero, the ALU returns A with carry zero; EX1's existing `en_c_eff` suppresses the architectural carry write. Counts 1–32 preserve the existing DSP product calculation: SHL uses index `n−1`, SHR uses its five-bit complement (`32−n`), and product bit 31 supplies carry. Counts above 32 produce zero and carry zero, while the existing nonzero-W2 carry-enable behavior remains. The direct-count tests exercise both directions at 0, 1, 31, 32, 33, 64, 65,536, `0x7FFFFFFF` and `0xFFFFFFFF`; EX1 checks carry output and zero-count carry-write suppression.

## Full processor progression

Setup and hold are minimum CLK slack across the reported corners. ALM deltas are candidate minus the immediately preceding accepted parent. Each row preserves 3 DSPs and 16 RAM blocks / 131,072 bits.

| Snapshot | Change from parent | ALMs | Δ ALMs | Registers | DSPs | RAM blocks | RAM bits | Setup slack (ns) | Hold slack (ns) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `baseline_20261216` | Fresh reference | 676 | — | 750 | 3 | 16 | 131,072 | 3.125 | 0.123 |
| `stackstep_01` | Shared SP increment/decrement | 672 | -4 | 750 | 3 | 16 | 131,072 | 3.194 | 0.151 |
| `rank2_lddata_01` | Remove MEM load-data gating | 660 | -12 | 750 | 3 | 16 | 131,072 | 2.563 | 0.124 |
| `data_ex1_swap_01` | Remove SWAP ALU-A valid select | 655 | -5 | 749 | 3 | 16 | 131,072 | 2.780 | 0.126 |
| `shift_w2_iso_03` | Direct W2 shift-count input | **641** | **-14** | 749 | 3 | 16 | 131,072 | 3.065 | 0.118 |

All setup and hold slack values remain positive. The final setup slack is 0.060 ns lower than the fresh baseline and 0.285 ns higher than the immediate 655-ALM parent; final hold slack is 0.005 ns lower than baseline. TNS is zero. No maximum-frequency increase is inferred from a single fitted result.

## Exact 132-case performance comparison

Every child `performance.json` matched its parent and the original reference case by case for cycles, stalls, hazards, holds and flushes. The suite contains the baseline/integration run, 50 IRQ injections, 80 reset injections and the logic run. These aggregate counts are shown for each progression point; equality was checked per named case as well as in total.

| Snapshot | Cases matched | Cycles | Stalls | Hazards | Holds | Flushes |
|---|---:|---:|---:|---:|---:|---:|
| `baseline_20261216` | Reference: 132 | 16,118 | 7,263 | 7,003 | 2,265 | 1,020 |
| `stackstep_01` | 132/132 | 16,118 | 7,263 | 7,003 | 2,265 | 1,020 |
| `rank2_lddata_01` | 132/132 | 16,118 | 7,263 | 7,003 | 2,265 | 1,020 |
| `data_ex1_swap_01` | 132/132 | 16,118 | 7,263 | 7,003 | 2,265 | 1,020 |
| `shift_w2_iso_03` | 132/132 | 16,118 | 7,263 | 7,003 | 2,265 | 1,020 |

The accepted stack, MEM and EX1 snapshots each passed 8 Python tests, all 15 required ModelSim markers and both processor benches. The final shift snapshot passed those checks plus the new `PASS tb_shift_w2_boundaries` marker, with 72 independent direct-count ALU cases and EX1 carry-enable assertions. Its Quartus full compilation succeeded with 0 errors and 18 warnings, produced `processor.sof`, and passed memory and positive-slack checks. The warnings include missing exact pin locations for 67 top-level pins, so external I/O timing remains incomplete.

## Rejected experiments

| Trial | Measured result | Why dropped |
|---|---:|---|
| Rank 1 frame/vector mux factoring | 685 ALMs from the 672 parent (+13) | Increased area. |
| Rank 3 binary memory owner/tag | 671 from 672 (-1), but 664 from the 660 parent (+4) | Its sibling saving did not carry to the accepted parent. |
| Rank 4 one-hot PC-source mux | 670 from 672 (-2), but 672 from the 660 parent (+12) | Its sibling saving did not carry to the accepted parent. |
| Rank 2 + Rank 3 + Rank 4 combination | 669 from the 660 parent (+9) | Combination increased area. |
| Rank 5 `recovery_select` reset/data gating | 661 from 660 (+1) | Increased area. |
| Rank 8 predictor decode sharing | 661 from 660 (+1) | Increased area. |
| Rank 6 hazard-event OR simplification | 660 from 660 (tie) | No strict ALM reduction. |

Earlier opcode, forwarding, shifter, ALU, fetch/IRQ and fitter-setting trials remain recorded in [AREA_RESULTS](AREA_RESULTS.md), [OPCODE_RESULTS](OPCODE_RESULTS.md), [SHIFT_MUX_RESULTS](SHIFT_MUX_RESULTS.md), [ALU_FORWARDING](ALU_FORWARDING.md), [IRQ_FETCH_RESULTS](IRQ_FETCH_RESULTS.md) and [FITTER_SETTINGS](FITTER_SETTINGS.md). Shift trials 43/44 are part of the historical baseline; the final direct W2 count path is distinct from trial 44's combined Operand-B selector.

## Files and evidence

Accepted synthesizable RTL changes across the full sequence are exactly [stack_control.vhd](../RTL/memory/stack_control.vhd), [mem_stage.vhd](../RTL/memory/mem_stage.vhd), [ex1_stage.vhd](../RTL/execution/ex1_stage.vhd) and [alu.vhd](../RTL/execution/alu.vhd). Supporting accepted verification changes include [tb_stack_control_area.vhd](../tb/tb_stack_control_area.vhd), [tb_member4_opt_b.vhd](../tb/tb_member4_opt_b.vhd), [tb_alu_equivalence.vhd](../tb/tb_alu_equivalence.vhd), [tb_alu_forward.vhd](../tb/tb_alu_forward.vhd), [run_all_available.do](../sim/run_all_available.do) and [measure_area.py](../verification/measure_area.py). The opcode decoder and public pipeline interfaces were not changed.

Full logs, `result.json`, per-case `performance.json`, fit summaries, STA reports and SOF files are retained locally under the five `build/area/<snapshot>` directories listed above. Generated build artifacts are excluded from Git.
