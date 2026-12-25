# Area reduction: 676 to 655 ALMs

## Decision

Keep the three verified RTL changes in [stack_control.vhd](../RTL/memory/stack_control.vhd#L55), [mem_stage.vhd](../RTL/memory/mem_stage.vhd#L190), and [ex1_stage.vhd](../RTL/execution/ex1_stage.vhd#L119). The measured design falls from 676 to 655 ALMs, a reduction of 21 ALMs (3.11%). Registers fall from 750 to 749 at the final step. DSP and RAM usage stay constant, and all 132 named performance cases match the original baseline exactly.

## Baseline and method

The baseline was a fresh measurement from branch `optimization/area-reduction`, revision `94ec826a3379613164be0e63e7128bca9e4ad92d`, with the then-current fitter-area setting. The device was Cyclone V `5CSEMA5F31C6`, clock constraint 20 ns, Quartus seed 1, and project-default parallelism (`--jobs 0`). Tools were Python 3.12.10, ModelSim 2020.1, and Quartus Prime Lite 20.1.1 Build 720. Quartus Lite 16.1.0.196 was not available.

The fresh reference was `baseline_20261216` (676 ALMs). `stackstep_01` was compared with it; `rank2_lddata_01` was compared with `stackstep_01`; and `data_ex1_swap_01` was compared with `rank2_lddata_01`. Each accepted child snapshot changed one synthesizable RTL file. The archived `sources.json` manifests confirm those single-file RTL deltas. The full measurement flow ran the Python suite, ModelSim suite, named performance comparison, and Quartus fit/timing analysis.

The `stackstep_01` fit needed a resumed Quartus run after the earlier attempts hit disk-full errors while writing the SOF. The successful result is in `build/area/stackstep_01/quartus_resume.log`; it reports a successful full compilation, 0 errors and 18 warnings, with the SOF and timing summary present. The accepted MEM and EX1 fits also completed successfully with 0 errors and 18 warnings. These generated snapshots are local evidence and are intentionally excluded from the commit.

## Accepted RTL changes and safety

### Shared stack-pointer step: 676 to 672 ALMs

In [stack_control.vhd](../RTL/memory/stack_control.vhd#L32), the separate 32-bit `sp_plus_1` and `sp_minus_1` values were replaced by `sp_step_up` and one 32-bit `sp_step`. The arithmetic at [lines 55–65](../RTL/memory/stack_control.vhd#L55) adds `0x00000001` for an increment or `0xFFFFFFFF` for a decrement. The shared result feeds the next-SP selector for update modes `01` and `10` at [lines 75–79](../RTL/memory/stack_control.vhd#L75), and its low 12 bits feed the selected `SP+1` address at [line 92](../RTL/memory/stack_control.vhd#L92).

This preserves the existing control pairing: POP/RET/RTI address `SP+1` and increment SP; PUSH/CALL and interrupt frame writes address SP and decrement it. The 32-bit architectural SP and 12-bit physical RAM address remain unchanged. The focused stack test covers reset, increment/decrement, page crossing, interrupt decrement and 32-bit wraparound; the Member 4 bench also asserts the POP pre-read SP and RAM address.

### Remove redundant MEM load-data validity gating: 672 to 660 ALMs

In [mem_stage.vhd](../RTL/memory/mem_stage.vhd#L190), a process that forced `ld_data_int` to zero unless `mem_valid='1'` and `older_kill='0'` was replaced by the direct I/O-versus-memory data selection at [line 196](../RTL/memory/mem_stage.vhd#L196). The value is an internal payload. `wb_valid_int` remains driven by `mem_done_int` at line 193; `mem_done_int` requires reset inactive, a valid non-killed MEM entry, no memory stall and a non-interrupt entry at lines 190–193. Register writes, RET/RTI and HALT effects remain validity-gated at lines 176–180, and the pipeline carries the WB valid bit with the payload.

Thus an empty or killed MEM slot may carry an arbitrary load-data value, but it cannot commit that value as an architectural register write or control effect. The change removes wide data-path gating without changing request, stall, memory-latency or valid/commit behavior.

### Remove `temp_valid` from the EX1 SWAP data select: 660 to 655 ALMs

In [ex1_stage.vhd](../RTL/execution/ex1_stage.vhd#L119), the `temp_valid_i` condition was removed from the 32-bit ALU-A selection at lines 119–120. SWAP phase 1 follows a phase-0 temporary capture. The validity signal still participates in `operands_ready` at lines 129–130, while the processor only fires EX1 for a valid, loaded, unflushed, non-reset instruction and asserts that `ex1_fire` implies `operands_ready` (`RTL/processor.vhd`, lines 128 and 152). Invalid payload therefore cannot advance into a committing instruction. Forwarded store data remains on the B operand path.

## Full processor comparison

Setup and hold values are the minimum CLK slack across the reported timing corners. Each performance row is the aggregate over the same 132 named cases; the complete per-case JSON files also compare exactly, not merely in aggregate. All performance counters are unchanged at each accepted step.

| Snapshot | Parent | ALMs (Δ vs parent) | Registers | DSPs | RAM blocks | RAM bits | Min setup slack (ns) | Min hold slack (ns) | Cases equal to baseline | Cycles | Stalls | Hazards | Holds | Flushes |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `baseline_20261216` | Reference | 676 (—) | 750 | 3 | 16 | 131,072 | 3.125 | 0.123 | 132/132 | 16,118 | 7,263 | 7,003 | 2,265 | 1,020 |
| `stackstep_01` | Baseline | 672 (-4) | 750 | 3 | 16 | 131,072 | 3.194 | 0.151 | 132/132 | 16,118 | 7,263 | 7,003 | 2,265 | 1,020 |
| `rank2_lddata_01` | Stack step | 660 (-12) | 750 | 3 | 16 | 131,072 | 2.563 | 0.124 | 132/132 | 16,118 | 7,263 | 7,003 | 2,265 | 1,020 |
| `data_ex1_swap_01` | MEM load-data | **655 (-5)** | 749 | 3 | 16 | 131,072 | 2.780 | 0.126 | 132/132 | 16,118 | 7,263 | 7,003 | 2,265 | 1,020 |

The full sequence saves 21 ALMs. Relative to the 676-ALM baseline, final minimum setup slack is 0.345 ns lower and minimum hold slack is 0.003 ns higher; both remain positive, and TNS is zero. From the immediate 660-ALM parent, the EX1 step raises minimum setup slack by 0.217 ns and hold slack by 0.002 ns. No maximum-frequency increase is inferred from one fit. The reports retain a limitation: exact pin locations are missing for 67 top-level pins, so external I/O timing is incomplete.

The 132 cases cover the baseline and logic program, 50 IRQ injections and 80 reset injections. Across those cases the exact aggregate cycles, stalls, hazards, holds and flushes are shown above; the per-case performance objects are equal between each child and its parent. Each accepted measurement passed 8 Python tests, all 15 required ModelSim markers, both processor benches, and a successful Quartus full fit. The stack step also passed its focused stack bench and POP address assertions.

## Rejected trials

| Trial | Measured result | Reason dropped |
|---|---:|---|
| Rank 1 frame/vector mux factoring | 685 ALMs from the 672 parent (+13) | Increased area. |
| Rank 3 binary memory owner/tag | 671 from the 672 parent (-1), but 664 from the accepted 660 parent (+4) | The sibling saving did not carry to the current parent; also reduced registers but increased ALMs on the comparable parent. |
| Rank 4 one-hot PC-source mux | 670 from the 672 parent (-2), but 672 from the accepted 660 parent (+12) | The sibling saving did not carry to the current parent. |
| Rank 2 + Rank 3 + Rank 4 combination | 669 from the 660 parent (+9) | Combination regressed area. |
| Rank 5 `recovery_select` data/reset gating | 661 from 660 (+1) | Increased area. |
| Rank 8 predictor decode sharing | 661 from 660 (+1) | Increased area. |
| Rank 6 hazard event OR simplification | 660 from 660 (tie) | No strict ALM saving; truth-table behavior was equivalent. |

Other opcode, shifter, forwarding, fetch/IRQ, ALU and fitter-setting trials remain documented in [AREA_RESULTS](AREA_RESULTS.md), [OPCODE_RESULTS](OPCODE_RESULTS.md), [SHIFT_MUX_RESULTS](SHIFT_MUX_RESULTS.md), [ALU_FORWARDING](ALU_FORWARDING.md), [IRQ_FETCH_RESULTS](IRQ_FETCH_RESULTS.md) and [FITTER_SETTINGS](FITTER_SETTINGS.md); they were not repeated here.

## Files and evidence

The three synthesis RTL changes are exactly the stack-control, MEM-stage and EX1-stage files linked above. Supporting validation changes are [tb_stack_control_area.vhd](../tb/tb_stack_control_area.vhd), the POP pre-read assertions in [tb_member4_opt_b.vhd](../tb/tb_member4_opt_b.vhd#L537), and the bench integration/output-path updates in [run_all_available.do](../sim/run_all_available.do#L4). The stack change is also documented in [STACK_POINTER_RESULTS.md](STACK_POINTER_RESULTS.md); the broader candidate audit is in [RTL_AREA_AUDIT.md](RTL_AREA_AUDIT.md).

Raw measured snapshots and logs are under `build/area/baseline_20261216`, `build/area/stackstep_01`, `build/area/rank2_lddata_01` and `build/area/data_ex1_swap_01`. They remain local evidence and are not included in Git. The fitted result JSON and STA summary for each snapshot record the values in the comparison table.
