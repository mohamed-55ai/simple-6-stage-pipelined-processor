# RTL area audit and ranks 1–4 | 17 December 2026

## Decision

Keep the MEM load-data selection change in [mem_stage.vhd](../RTL/memory/mem_stage.vhd) and the EX1 SWAP operand change in [ex1_stage.vhd](../RTL/execution/ex1_stage.vhd). Rank 2 reduced the 672-ALM parent to 660 ALMs; the targeted EX1 valid-gate removal then reduced it to 655. All 132 performance cases match exactly. Rank 1 increased area. Ranks 3 and 4 looked smaller as siblings of the 672-ALM parent, but increased area on the accepted 660-ALM parent. The final pass on Ranks 5, 8 and 6 found no strict area reduction.

The earlier stack-pointer step change remains integrated. Together with Rank 2 and the EX1 change, the accepted work reduces the fresh 676-ALM baseline to 655 ALMs, saving 21 ALMs. The final source, test, simulation and Quartus input files match the verified `data_ex1_swap_01` snapshot exactly (68 files across the seven measured input directories).

## Baseline and method

The branch is `optimization/area-reduction` at `94ec826a3379613164be0e63e7128bca9e4ad92d`, with existing uncommitted work preserved. The fixed target is Cyclone V `5CSEMA5F31C6`, a 20 ns `CLK`, `OPTIMIZATION_TECHNIQUE AREA`, Quartus seed 1 and project-default parallelism (`--jobs 0`). Tools were Python 3.12.10, ModelSim 2020.1 and Quartus Prime Lite 20.1.1 Build 720. Quartus 16.1.0.196 is not installed, so these results use the available 20.1 release.

The measured parent was the fully verified `stackstep_01` snapshot: 672 ALMs, 750 registers, 3 DSPs, 16 RAM blocks, 131,072 block-memory bits, 3.194 ns minimum setup slack and 0.151 ns minimum hold slack. Its full fit, timing report, 8-test Python run, 15 required ModelSim markers and 132-case performance file are retained under [`build/area/stackstep_01`](../build/area/stackstep_01/).

Each initial candidate was a fresh sibling of that snapshot and changed one RTL file. The follow-up Rank 3 and Rank 4 candidates were fresh siblings of `rank2_lddata_01`, the accepted 660-ALM parent. Runs used `verification.measure_area.snapshot()` and `measure(candidate, 0, parent_label)`, which perform the same Python, ModelSim, per-case comparison and full Quartus flow as the CLI. A temporary `R:` drive was only a path alias to this repository on `C:` because Quartus 20.1 rejected the workspace path with spaces. `TMP` and `TEMP` pointed to `C:\Users\MO 2025\AppData\Local\Temp`; no scratch or build data was placed on a small virtual volume. After cleanup, `Get-PSDrive C` reported about 12.8 GB free.

## Fitter audit and candidate order

The parent `processor.fit.rpt` reports 671.5 ALMs needed for the top design, rounded to the 672-ALM fit summary. In the entity table, the number outside parentheses includes descendants; the number in parentheses is the entity's own direct estimate. Do not add inclusive parent estimates to child rows.

| Fitter entity | Inclusive / direct ALM estimate | Relevant mapping | Candidate relevance |
|---|---:|---:|---|
| `ex1_stage` | 230.5 / 79.1 | Contains the 112.7-ALM ALU, 27.1-ALM forwarding unit and 10.1-ALM swap temporary | Large, but arithmetic, shifts, forwarding and payload choices have prior trials; see [area](AREA_RESULTS.md), [ALU/forwarding](ALU_FORWARDING.md) and [shift](SHIFT_MUX_RESULTS.md) reports. |
| `fetch_unit` | 45.5 / 45.5 | 66 combinational ALUTs, 94 registers | Fetch queue and address work is already covered in [pipeline](PIPELINE_AREA.md) and [IRQ/fetch](IRQ_FETCH_RESULTS.md); Rank 4 tests the separate PC controller. |
| `interrupt_controller` | 29.8 / 29.8 | 61 combinational ALUTs, 27 registers | Saved-PC sharing is already documented; Rank 1 targets the adjacent frame/vector mux path. |
| `frame_vector_path` | 16.5 / 16.5 | 48 combinational ALUTs | Rank 1's address/write-data mux factoring. |
| `mem_stage` | 86.0 / 2.9 | 168 combinational ALUTs in the hierarchy, including children | Rank 2 removes a 32-bit validity/kill gate from an internal load-data value whose architectural use is guarded by MEM validity. |
| `memory_controller` | 16.1 / 16.1 | 27 combinational ALUTs, 17 registers | Rank 3 tests a two-bit owner/tag representation. |
| `pc_controller` | 22.2 / 22.2 | 32 combinational ALUTs, 16 registers | Rank 4 factors recovery, prediction and sequential-PC data selection. |
| `data_access_control` | 21.4 / 21.4 | 48 combinational ALUTs, 21 registers | Pending address and completion state are tied to synchronous memory response/handshake behavior. |
| `stack_control` | 13.2 / 13.2 | 28 combinational ALUTs | Shared ±1 arithmetic is already the accepted [stack-step change](STACK_POINTER_RESULTS.md). |
| `hazard_control` / `recovery_select` | 9.3 / 7.2 | 20 / 15 combinational ALUTs | Rank 6's priority-OR simplification tied; Rank 5's reset-mask removal increased area. |
| `register_file` | 49.7 / 9.7 | Two 20-ALM MLABs | Preserve inferred memory; see [MLAB/DSP results](MLAB_DSP_RESULTS.md). |

Other synthesizable files were checked for an area path or a reason not to change them in this pass:

| RTL file | Audit disposition |
|---|---|
| `Common/isa_pkg.vhd` | Shared types/constants; no standalone logic saving. Preserve ISA widths and encodings. |
| `processor.vhd` | Top-level wiring; no independent datapath block to remove. |
| `pipeline/pipeline_registers.vhd` | Existing payload-width reductions are documented in [pipeline results](PIPELINE_AREA.md). Payload bits already remain unreset/unflushed; keep upper architectural data and valid/hold behavior. |
| `control/halt_control.vhd` | About 1 ALM; small state with externally visible stop/hold semantics. |
| `control/hazard_control.vhd` | About 9.3 ALMs; Rank 6's Boolean simplification preserved all 16 event combinations but tied area. |
| `control/recovery_select.vhd` | About 7.2 ALMs; Rank 5's reset-free target mux passed regression but added 1 ALM. |
| `decode/id_stage.vhd` | Decode/register-file integration; avoid duplicating control or changing stage-valid behavior. |
| `decode/opcode_decoder.vhd` | Grouping/recode variants are recorded in [opcode results](OPCODE_RESULTS.md); no repeat. |
| `decode/register_file.vhd` | MLAB-backed implementation; preserve RAM inference and simultaneous read/write semantics. |
| `execution/alu.vhd` | About 112.7 ALMs; shared adder/shifter are already in place, and earlier decode grouping regressed area. |
| `execution/ccr.vhd` | About 4 ALMs; small block with flag-update priority constraints. |
| `execution/ex1_stage.vhd` | Largest inclusive datapath; prior ALU/forwarding and payload trials are documented. The final pass removed `temp_valid` from the 32-bit SWAP ALU-A select after tracing the valid/phase guards. |
| `execution/ex2_stage.vhd` | About 10.7 ALMs inclusive; branch resolution and effective-address logic are small and behavior-sensitive. |
| `execution/forwarding_unit.vhd` | About 27.1 ALMs; producer priority/readiness behavior is covered by prior [forwarding trials](ALU_FORWARDING.md). |
| `if/fetch_stage.vhd` | Existing queue work is documented; Rank 4 is the tested PC-source change. |
| `io/input_interface.vhd` | About 4 ALMs and 33 registers; retain input sampling timing. |
| `io/output_interface.vhd` | About 1.8 ALMs and 33 registers; retain output register and write timing. |
| `memory/data_access_control.vhd` | Preserve synchronous read latency, pending address and completion handshakes. |
| `memory/interrupt_controller.vhd` | Prior resume-PC sharing is retained; Rank 1's separate frame/vector mux experiment was rejected. |
| `memory/mem_stage.vhd` | Rank 2 is the sole selected change from this round. |
| `memory/memory_controller.vhd` | Rank 3's binary owner/tag trial is rejected when added to the current parent. |
| `memory/stack_control.vhd` | Shared stack step remains accepted; page crossing and wrap tests passed. |
| `memory/unified_ram.vhd` | Keep 16 M10Ks and all 131,072 block-memory bits. |
| `predict/branch_predictor.vhd` | Small static predictor; Rank 8's shared complete-target decode preserved outputs but added 1 ALM. |
| `wb/wb_stage.vhd` | Existing writeback selection and MEM/WB register reduction are documented in [area results](AREA_RESULTS.md). |

The other historical experiments were not repeated: opcode/decoder variants in [OPCODE_RESULTS](OPCODE_RESULTS.md), shifter and forwarding changes in [SHIFT_MUX_RESULTS](SHIFT_MUX_RESULTS.md), IRQ/fetch state sharing in [IRQ_FETCH_RESULTS](IRQ_FETCH_RESULTS.md), fitter settings in [FITTER_SETTINGS](FITTER_SETTINGS.md), and ALU/forwarding/pipeline variants in [AREA_RESULTS](AREA_RESULTS.md), [ALU_FORWARDING](ALU_FORWARDING.md), [PIPELINE_AREA](PIPELINE_AREA.md) and [MLAB_DSP_RESULTS](MLAB_DSP_RESULTS.md).

## Full processor results

Each delta is candidate minus its measured parent. All fits used the same target and settings. Every row retained 3 DSPs, 16 RAM blocks and 131,072 block-memory bits.

| Trial | Parent | Change | ALMs | Δ ALMs | Registers | Setup ns | Hold ns | Decision |
|---|---|---|---:|---:|---:|---:|---:|---|
| `stackstep_01` | fresh 676-ALM baseline | Shared stack ±1 step | 672 | -4 | 750 | 3.194 | 0.151 | Accepted parent |
| `rank1_frame_02` | `stackstep_01` | Factor frame/vector address and write-data mux | 685 | +13 | 750 | 3.225 | 0.125 | Reject |
| `rank2_lddata_01` | `stackstep_01` | Remove internal load-data valid/kill gate | 660 | -12 | 750 | 2.563 | 0.124 | **Keep** |
| `rank3_memtag_03` | `stackstep_01` | Encode owner/tag in two bits | 671 | -1 | 748 | 1.643 | 0.127 | Reject cumulatively |
| `rank4_pcmux_02` | `stackstep_01` | One-hot mask PC recovery/prediction/sequential sources | 670 | -2 | 750 | 2.524 | 0.121 | Reject cumulatively |
| `rank3_on660_01` | `rank2_lddata_01` | Rank 3 alone on current parent | 664 | +4 | 748 | 3.098 | 0.123 | Reject |
| `rank4_on660_01` | `rank2_lddata_01` | Rank 4 alone on current parent | 672 | +12 | 750 | 2.706 | 0.125 | Reject |
| `accepted_combo_01` | `rank2_lddata_01` | Rank 2 + Rank 3 + Rank 4 | 669 | +9 | 748 | 2.729 | 0.126 | Reject combination |

Ranks 3 and 4 each reduced the sibling fit by one and two ALMs, respectively, but those savings did not carry into the accepted Rank 2 design. The current-parent tests increased area, so neither RTL change is integrated. This demonstrates why sibling deltas cannot be added to predict a combined fit.

## Final pass from the 660-ALM parent

The next trials started from the verified Rank 2 snapshot and changed one RTL file each. The Rank 5 `rec_target` mux keeps the WB > MEM > EX2 priority but no longer masks its data with reset; `rec_valid` and source/suppression outputs retain their reset behavior. Rank 8 expresses the static JMP/CALL decode once and shares it between `pred_taken` and `pred_pc`, while preserving `pred_pc=seq_pc` for incomplete candidates. Rank 6 replaces ORs of priority-masked recovery winners with equivalent ORs of raw recovery events; `recovery_select` still chooses the winning target. The 16 combinations of WB, MEM, EX2 and prediction events matched the prior hazard outputs.

| Trial | Parent | Change | ALMs | Δ ALMs | Registers | Setup ns | Hold ns | Decision |
|---|---|---|---:|---:|---:|---:|---:|---|
| `rank5_recdata_01` | `rank2_lddata_01` | Remove reset mask from recovery target data | 661 | +1 | 750 | 3.747 | 0.125 | Reject |
| `rank8_predict_01` | `rank2_lddata_01` | Share static predictor target decode | 661 | +1 | 750 | 2.896 | 0.120 | Reject |
| `rank6_hazard_01` | `rank2_lddata_01` | Simplify recovery/flush event ORs | 660 | 0 | 750 | 2.563 | 0.124 | Reject tie |
| `data_ex1_swap_01` | `rank2_lddata_01` | Remove `temp_valid` from 32-bit SWAP ALU-A data select | 655 | -5 | 749 | 2.780 | 0.126 | **Keep** |

The data-path review found no reset/flush clearing on pipeline payload buses: `if_id_register`, `ex1_ex2_register` and `ex2_mem_register` invalidate their valid bits while retaining payload; MEM/WB retains payload and clears valid/commit state. `id_ex1_register` also clears `ctrl.reg_write` on reset as an explicit reset contract; that one-bit control is not a datapath gate and remains unchanged. The ALU is combinational and has no valid/reset input; its arithmetic and shift structures are covered by earlier reports.

In EX1, `temp_valid` still checks the SWAP capture protocol through `operands_ready`. The ID swap controller enters phase 1 only after phase 0 fires, reset/kill returns it to phase 0, and the processor asserts `ex1_fire` implies `operands_ready`. Removing the validity term from the ALU-A data mux can change only an invalid, uncommitted data value; valid payload, flags and architectural writes remain gated by `ex1_fire` and downstream valid. The full simulation, including that assertion, passed.

All four final-pass candidates passed 8 Python tests, all 15 required ModelSim markers, successful Quartus compilation with 0 errors / 18 warnings, and exact 132-case performance comparison against their parent. Rank 6's truth-table check also passed all 16 event combinations. All kept and rejected fits retained 3 DSPs, 16 RAM blocks and 131,072 block-memory bits.

## Regression and timing

Every full candidate passed all 8 Python tests, all 15 required ModelSim markers, both processor benches and a successful Quartus full compilation (0 errors, 18 warnings). Each candidate had exactly 132 parsed performance cases and zero per-case mismatches against its stated parent, across cycles, stalls, hazards, holds and flushes. The suite includes the baseline/logic cases, 50 IRQ injections and 80 reset injections. Rank 1 also passed its focused frame/vector testbench.

| Aggregate counter | Parent `rank2_lddata_01` | Final selected `data_ex1_swap_01` | Δ |
|---|---:|---:|---:|
| Cycles | 16,118 | 16,118 | 0 |
| Stalls | 7,263 | 7,263 | 0 |
| Hazards | 7,003 | 7,003 | 0 |
| Holds | 2,265 | 2,265 | 0 |
| Flushes | 1,020 | 1,020 | 0 |

The final 655-ALM fit has minimum setup slack 0.217 ns higher and minimum hold slack 0.002 ns higher than the 660-ALM parent. Both remain positive against the 20 ns clock constraint, and all per-case counters are identical; no maximum-frequency claim is made. The selected run kept the required M10K and DSP resources. The 18 Quartus warnings include missing exact pin locations for the 67 top-level pins, so external I/O timing is incomplete.

## Evidence and repository state

- Kept full winning snapshot, logs, `.sof`, Fitter and STA reports: [`data_ex1_swap_01`](../build/area/data_ex1_swap_01/). The preceding 660-ALM parent is [`rank2_lddata_01`](../build/area/rank2_lddata_01/).
- Accepted 672-ALM parent: [`stackstep_01`](../build/area/stackstep_01/).
- Rejected snapshots were reduced to source, logs, results and fit/STA summaries under [`audit_evidence`](../build/area/audit_evidence/); their large Quartus build databases were deleted after review.
- The final RTL inputs match all 68 relevant files in `data_ex1_swap_01`; no extra final build was needed after integrating the tested EX1 file.
- Changes are local and uncommitted. No push was made.
