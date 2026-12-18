# Full-design area reduction: 676-ALM baseline through the 637-ALM best

## Decision

Keep the four verified RTL optimizations documented below, the EX1 forwarded-B reuse, and the later ID/EX1 timing improvement. The fitted design falls from 676 to 637 ALMs, saving 39 ALMs (5.77%). The latest fit has 749 registers, 3 DSPs and 16 M10Ks holding 131,072 bits. Every one of the 132 named performance cases matches exactly.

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

In [ex1_stage.vhd](../RTL/execution/ex1_stage.vhd#L119), `temp_valid_i` was removed from the 32-bit SWAP ALU-A selection at lines 119–120. SWAP phase 1 follows a fired phase-0 capture; `temp_valid_i` still gates `operands_ready` at lines 129–130, and the processor asserts that `ex1_fire` implies readiness at [processor.vhd line 152](../RTL/processor.vhd#L152). Thus an invalid temporary value cannot advance as a committing instruction. Store data remains on forwarded operand B.

### Isolate the W2 shift count from the Operand-B mux: 655 → 641 ALMs

The decoder remains unchanged: SHL/SHR select W2 as their count source and retain their existing flag controls. In [ex1_stage.vhd line 123](../RTL/execution/ex1_stage.vhd#L123), W2 continues to feed the separate ALU shift-count input. The later forwarding follow-up below replaces the raw-source ALU-B mux with selected `fwd_b_i` while retaining the immediate W2 bypass at [line 122](../RTL/execution/ex1_stage.vhd#L122).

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

## Cyclone V DSP arithmetic evaluation | 18 December 2026

### Decision

Reject the shared-multiplier arithmetic trial. It changed only an isolated snapshot and increased full-design utilization from 641 to 676 ALMs (+35); setup slack also fell by 1.126 ns. The fitted design still used the same three DSPs in the same multiplier modes, with no DSP output-adder or accumulator feature enabled. The accepted RTL at commit `e8d0364cbca479547b503522fdee5ef45fc2cb26` remains unchanged, and the best measured design remains 641 ALMs. README status therefore remains correct.

### Feasibility assessment

The fresh parent Fitter report assigns all three DSPs to `alu:arithmetic`: two blocks are in **Two Independent 18x18** mode and one is in **Sum of two 18x18** mode. All DSP input and output registers are unregistered. The Fitter reports no dedicated output-adder chain and no output accumulator. These are the blocks already used for the 32-bit shift product.

Cyclone V does contain a 64-bit adder associated with its accumulator and supports multiplier-adder configurations. Quartus documents inference for multiply-adder expressions, and its ALTMULT_ADD component supports an unregistered output configuration. This can be combinational, with no hidden cycle, if the registers remain bypassed. The hard arithmetic is organized around multiplier products, however; these reports do not show a free-standing 32-bit add/sub unit that the existing shift DSPs can dynamically switch into. A 33-bit result can preserve ADD carry and SUB borrow, but fitting the correct carry/borrow behavior still requires the arithmetic datapath to map to that hard mode. See Intel's [Cyclone V supported DSP modes](https://docs.altera.com/r/docs/683375/current/cyclone-v-device-handbook-volume-1-device-interfaces-and-integration/supported-operational-modes-in-cyclone-v-devices), [accumulator and chainout adder](https://docs.altera.com/r/docs/683375/current/cyclone-v-device-handbook-volume-1-device-interfaces-and-integration/accumulator-and-chainout-adder), and [Quartus multiply-adder inference guidance](https://docs.altera.com/r/docs/683323/18.1/intel-quartus-prime-standard-edition-user-guide-design-recommendations/inferring-multiply-accumulator-and-multiply-adder-functions).

Using extra DSPs for a 32-bit ADD/SUB path is technically possible only with a deliberate split/product-sum implementation and explicit carry or borrow handling between subwords. That adds DSP blocks, operand/control selection and a new carry path alongside the existing three-block shifter. Because the isolated shared-path test below failed to infer the desired DSP adder and made both area and setup slack materially worse, I did not proceed to a device-specific split-DSP implementation in this pass; there is no measured evidence that its additional blocks would save ALMs or preserve the current timing margin.

### Isolated experiment and fitted results

The branch was clean at the accepted SHA above. A fresh baseline snapshot, `dsp_arith_base_02`, was measured before editing. The trial snapshot, `dsp_arith_mac_01`, changed only its copy of `RTL/execution/alu.vhd`. Its `dsp_factor` selected the existing one-hot shift factor for SHL/SHR and one for ADD/SUB/INC; the shared `dsp_product` then supplied the ALU left operand for those arithmetic operations. The existing 33-bit ALU sum, subtraction complement/carry-in, result, and flag equations were retained. CMP still uses the SUB ALU function and IADD the ADD function; the decoder and instruction controls were not changed.

This tests whether Quartus can absorb that arithmetic sum into the already inferred shift multiplier's DSP adder. It did not: the arithmetic still mapped through ALUTs, and the Fitter kept the same three multiplier-only DSP blocks. The extra factor selection and product routing raised the ALU hierarchy estimate from 113.1 to 149.0 ALMs and the reported ALUT count from 209 to 283.

| Fit | ALMs | Δ ALMs | ALU hierarchy ALMs | Registers | DSPs | RAM blocks / bits | Minimum setup ns | Minimum hold ns |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Fresh 641 parent (`dsp_arith_base_02`) | 641 | — | 113.1 | 749 | 3 | 16 / 131,072 | 3.065 | 0.118 |
| Shared multiplier arithmetic (`dsp_arith_mac_01`) | 676 | +35 | 149.0 | 749 | 3 | 16 / 131,072 | 1.939 | 0.122 |

Both full fits completed successfully with zero setup/hold TNS and positive minimum CLK setup/hold slack. The candidate's constrained setup slack is lower by 1.126 ns; the result does not indicate a frequency improvement. Both fits retain the project’s existing caveat: exact pin locations are missing for 67 top-level pins, so external I/O timing is incomplete.

### Verification

The fresh parent and isolated candidate each passed all 8 Python tests and all 16 required ModelSim markers. Both processor benches (`tb_processor` and `tb_logic_program`) passed. `tb_alu_equivalence` passed its 6,720 vectors, including all pairings of the arithmetic boundary operands and explicit expected Carry/borrow, Zero and Negative checks for ADD, SUB and INC; the shift boundary checks also passed. The trial's `performance.json` matched the fresh parent case by case for all 132 cases.

| Metric | Fresh parent | Candidate | Δ |
|---|---:|---:|---:|
| Cases matched | 132 | 132 | 0 |
| Cycles | 16,118 | 16,118 | 0 |
| Stalls | 7,263 | 7,263 | 0 |
| Hazards | 7,003 | 7,003 | 0 |
| Holds | 2,265 | 2,265 | 0 |
| Flushes | 1,020 | 1,020 | 0 |

The new baseline also matched the accepted `shift_w2_iso_03` performance file in all 132 cases and reproduced its 641 / 749 / 3 / 16 / 131,072 resource counts and 3.065 / 0.118 ns minimum setup/hold slack. Quartus Lite was 20.1.1 Build 720, target Cyclone V `5CSEMA5F31C6`, clock 20 ns, seed 1 and project-default jobs (`--jobs 0`). Quartus was launched from an `R:` alias mapped to this repository's `build/area` directory on C:, because its canonical C: project path contains spaces and Quartus rejects it. `Get-PSDrive C,R` reported identical free space; all snapshot and Quartus data remained physically on C:. The measurement module's prepared-snapshot API was used as allowed by Section 5 of `AGENTS.md`:

```powershell
subst R: "<repo>\build\area"
python -c "import verification.measure_area as m; from pathlib import Path; p=Path(r'R:\dsp_arith_base_02'); m.snapshot(m.ROOT,p); m.measure(p,0)"
python -c "import verification.measure_area as m; from pathlib import Path; p=Path(r'R:\dsp_arith_mac_01'); m.measure(p,0,'dsp_arith_base_02')"
```

The initial CLI path check, `dsp_arith_base_01`, stopped before Quartus compilation because Quartus canonicalized the spaced C: path; that incomplete run was removed and is not included in the results.

### Reproducible artifacts and cleanup

The isolated candidate RTL is [available in its snapshot](../build/area/dsp_arith_mac_01/RTL/execution/alu.vhd). The [candidate Fitter report](../build/area/dsp_arith_mac_01/build/processor/processor.fit.rpt), [fit summary](../build/area/dsp_arith_mac_01/build/processor/processor.fit.summary), [STA summary](../build/area/dsp_arith_mac_01/build/processor/processor.sta.summary), [result JSON](../build/area/dsp_arith_mac_01/result.json), [performance cases](../build/area/dsp_arith_mac_01/performance.json), [Python log](../build/area/dsp_arith_mac_01/python.log), [simulation log](../build/area/dsp_arith_mac_01/simulation.log), and [Quartus log](../build/area/dsp_arith_mac_01/quartus.log) retain the measured evidence. No active RTL, testbench, README or other documentation file was changed for the DSP arithmetic experiment; the separate forwarding follow-up is recorded below.

## Forwarding and operand-selection follow-up: 641 to 637 ALMs

### Decision and prior-trial check

Keep the shared forwarded-B data path. It reduces the full fit by 4 ALMs on the 641-ALM parent in two full runs with identical Quartus settings and identical 637-ALM results. The source is a distinct follow-up to the earlier selector work: trial 44 in [SHIFT_MUX_RESULTS.md](SHIFT_MUX_RESULTS.md) combines the immediate bit with the encoded B forwarding selector and drives a separate ALU mux; that accepted mux is part of the 641-ALM parent. The new version instead reuses the forwarding unit's existing `fwd_b` data output for both the ALU and store-data path. The old [28_forward](ALU_FORWARDING.md) trial selected a producer before routing data/readiness; [29_forward_enable](ALU_FORWARDING.md) changed shared write-enable/priority logic and added 6 ALMs on its older parent. Neither tried this data-bus reuse on the present parent. The already accepted SWAP change still removes `temp_valid` only from the ALU-A data select while retaining it in `operands_ready`; this experiment does not change SWAP or operand A.

### RTL change and safety

In [ex1_stage.vhd](../RTL/execution/ex1_stage.vhd#L122), the private `alu_b_sel` signal and 5-way raw-data mux were removed. The `forwarding_unit` interface and implementation are unchanged; its selector outputs are left open in EX1 because the selected `fwd_b_i` bus now supplies the non-immediate ALU operand directly. `alu_b_i` selects W2 when `alu_src2_imm='1'`, otherwise `fwd_b_i`. `store_data` continues to use `fwd_b_i`.

The former mux selected RF_B/EX1/EX2/WB from the same `select_b_i` generated alongside `fwd_b_i`; when `use_b='0'` or no producer matches, both paths choose RF_B. For a match, both choose the youngest matching producer. Its readiness remains tied to that same producer, so a younger unavailable value still blocks older matches and `operands_ready` still stalls the consumer. Immediate instructions still bypass forwarded B with W2; the forwarded/store value itself remains unchanged. Operand A, base address, ALU/Carry behavior, the SWAP temporary capture/consume protocol, and stage latency are unchanged.

The new [tb_ex1_operand_share.vhd](../tb/tb_ex1_operand_share.vhd) checks seven directed cases: register-file fallback; simultaneous EX1/EX2/WB matches with youngest EX1 selection for both operands; an unready youngest match blocking older values; mixed EX2-B/WB-A selection; WB-B forwarding; immediate W2 bypass while store data remains forwarded; and SWAP temporary capture/consume plus readiness invalidation. The existing `tb_alu_forward` exhaustive test still covers 110,592 forwarding combinations.

### Full-fit results

The baseline was the fresh, hash-verified `dsp_arith_base_02` snapshot. Candidate and repeat used Quartus Prime Lite 20.1.1 Build 720, Cyclone V `5CSEMA5F31C6`, 20 ns CLK, seed 1 and `--jobs 0`. Each passed all 8 Python tests, all 17 ModelSim markers, both processor benches, the directed EX1 test and a successful full Quartus compilation (0 errors, 17 warnings). Candidate and repeat each produced `processor.fit.summary`, `processor.sta.summary` and `processor.sof`; setup/hold TNS were zero.

| Run | Parent | ALMs | Δ ALMs | Registers | DSPs | RAM blocks / bits | Minimum setup ns | Minimum hold ns |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `dsp_arith_base_02` | verified 641 parent | 641 | — | 749 | 3 | 16 / 131,072 | 3.065 | 0.118 |
| `fwd_operand_share_01` | `dsp_arith_base_02` | 637 | -4 | 749 | 3 | 16 / 131,072 | 2.814 | 0.120 |
| `fwd_operand_share_repeat_01` | `dsp_arith_base_02` | 637 | -4 | 749 | 3 | 16 / 131,072 | 2.814 | 0.120 |

All CLK setup and hold corners remain positive. Minimum setup slack decreases by 0.251 ns and minimum hold slack increases by 0.002 ns; the change makes no maximum-frequency claim. Fitter attribution moves between hierarchy rows: EX1 inclusive/direct estimate changes from 193.5/41.9 to 191.6/20.8 ALMs while the forwarding-unit estimate changes from 27.2 to 49.2 ALMs as the selected data bus now also feeds the ALU. These are hierarchy estimates, not additive top-level resource counts; the full fitted design is 4 ALMs smaller. Exact M10K and DSP counts remain unchanged. Quartus still reports no exact pin locations for 67 top-level pins, so external I/O timing is incomplete.

The candidate and repeat `performance.json` files are exactly equal to the parent for all 132 named cases. Counts are unchanged: 16,118 cycles, 7,263 stalls, 7,003 hazards, 2,265 holds and 1,020 flushes. Full logs and reports are retained in [`fwd_operand_share_01`](../build/area/fwd_operand_share_01/) and [`fwd_operand_share_repeat_01`](../build/area/fwd_operand_share_repeat_01/); the verified parent is [`dsp_arith_base_02`](../build/area/dsp_arith_base_02/).
## Pipeline register audit and enable trials: 637 ALMs

### Decision and method

Keep the ID/EX1 payload enable change in [pipeline_registers.vhd](../RTL/pipeline/pipeline_registers.vhd#L48). It ties the parent at 637 ALMs and 749 registers, with a repeated minimum setup slack improvement from 2.814 to 3.492 ns and hold from 0.120 to 0.122 ns. **No trial reduced ALMs below 637.** The selected change is a timing improvement at equal area; it makes the ID/EX1 field assignments explicit.

The accepted parent [fwd_operand_share_01](../build/area/fwd_operand_share_01/) matched the checkout across all seven measured input directories before testing. Its successful fit, 8 Python tests, ModelSim markers and 132-case performance file were checked. Each candidate was a fresh snapshot and used `measure(candidate, 0, parent_label)`, the prepared-snapshot equivalent of `--jobs 0 --compare`. Quartus ran through an `R:` alias to `build/area` on C: because the canonical workspace path contains spaces. The target was Cyclone V `5CSEMA5F31C6`, 20 ns CLK, seed 1, project defaults, Quartus Prime Lite 20.1.1 Build 720, ModelSim 2020.1 and Python 3.12.10.

### Fitter attribution

These are direct entity estimates from `processor.fit.rpt`, not independent full-design ALM counts. Packing and attribution can shift between entities. The current fit summary is authoritative.

| Boundary | Parent ALM estimate | Selected ALM estimate | Registers in selected fit | Combinational ALUTs in selected fit |
|---|---:|---:|---:|---:|
| IF/ID | 12.0 | 13.1 | 62 | 1 |
| ID/EX1 | 54.9 | 55.5 | 149 | 4 |
| EX1/EX2 | 29.8 | 31.6 | 96 | 4 |
| EX2/MEM | 22.0 | 21.4 | 75 | 3 |
| MEM/WB | 13.6 | 14.2 | 41 | 2 |

### Field audit

The record definitions are in [isa_pkg.vhd](../RTL/Common/isa_pkg.vhd#L190). The tables name the last meaningful consumer; fields may pass through an earlier boundary before that use. `valid` is separate from the payload. A live entry must hold its payload when the stage cannot advance.

#### IF/ID

| Field | Last use and disposition |
|---|---|
| `w1` | ID decodes opcode bits 31:27, register fields 26:18 and interrupt index bit 0. Reserved bits 17:1 have no consumer; preserve the interface. |
| `w2` | ID passes the full 32 bits to EX1 for immediates and shift counts; its low 12 bits continue to EX2 as the target/offset. |
| `pc` | Copied through ID/EX1 to EX1/EX2 but has no reader there. The fitted design prunes this chain; it is not an area-saving candidate. |
| `seq_pc` | EX2 branch comparison and MEM interrupt/CALL frame handling. Retain all 12 bits. |
| `pred_taken` | EX2 selects the followed PC from target or sequential PC. |
| `pred_valid` | EX2 branch resolution uses prediction validity. |
| `valid` | ID, hazard and swap control qualify admission. Reset/flush beat `packet_fire`; admission beats consume. Consume clears only validity. |

#### ID/EX1

| Field | Last use and disposition |
|---|---|
| `pc` | Only copied to EX1/EX2 `pc`; no downstream reader, pruned in the fit. |
| `seq_pc` | EX2 branch comparison and MEM interrupt/CALL frame handling. |
| `pred_taken`, `pred_valid` | EX2 prediction and recovery. |
| `read_data1` | EX1 forwarding fallback, ALU A, base address and SWAP temporary capture. |
| `read_data2` | EX1 forwarding fallback, ALU B and store/output data. |
| `w2` | Full-width EX1 immediate and shift count; low 12 bits feed EX2 target/offset. Do not truncate. |
| `int_idx` | MEM interrupt vector selection after EX1/EX2 and EX2/MEM. |
| `use_a`, `use_b` | EX1 forwarding selection and readiness. |
| `rsrc1`, `rsrc2` | EX1 producer matching; younger unready matches must block older matches. |
| `rdst` | Forwarding/hazard destination and eventual WB register destination. |
| `alu_op`, `alu_src2` | EX1 ALU operation and W2 versus forwarded B selection. |
| `en_c` | EX1 suppresses zero-shift carry updates; the resulting enable reaches EX2 CCR. |
| `en_z`, `en_n` | EX2 CCR update enables. |
| `is_shift` | EX1 carry enable qualification. |
| `is_swap`, `swap_phase` | EX1 temporary capture/select and readiness for both SWAP phases. |
| `branch_type` | EX2 branch resolution and CCR handling. |
| `ctrl` | Carried through EX1/EX2 and EX2/MEM; individual consumers are listed below. `reg_write` also feeds hazard/forwarding. |
| `valid` | EX1 fire and hazard checks. Reset beats flush and load; reset clears `valid` and `ctrl.reg_write`, flush clears `valid`, load admits `d.valid`. |

#### EX1/EX2

| Field | Last use and disposition |
|---|---|
| `payload` | EX1 forwarding, then EX2/MEM and MEM/WB as ALU result, input sample or store value. Retain all 32 bits. |
| `w2` | EX2 branch target and effective-address offset, 12 bits. |
| `base` | EX2 effective-address adder, 12 bits. |
| `pc` | No reader after this boundary; synthesis prunes it. |
| `seq_pc` | EX2 sequential branch path and MEM interrupt/CALL frame. |
| `pred_taken`, `pred_valid` | EX2 reconstructs the followed PC and checks prediction validity. |
| `alu_flags`, `en_z`, `en_n`, `en_c_eff` | EX2 CCR result and update enables. |
| `int_idx` | MEM interrupt vector selection. |
| `rd` | Hazard/forwarding and WB destination. |
| `branch_type` | EX2 branch resolution and CCR. |
| `ctrl` | MEM controls and eventual WB controls; see shared control fields below. |
| `valid` | EX2 fire and forwarding/hazards. Reset/flush invalidate first; load beats consume; consume alone clears valid. Top-level consume is tied low. |

#### EX2/MEM

| Field | Last use and disposition |
|---|---|
| `ls_addr` | MEM load/store address. |
| `payload` | MEM data, store/output data or ALU result; also supplies the forwarding/WB selection path. |
| `seq_pc` | MEM software interrupt/CALL frame. |
| `int_idx` | MEM interrupt vector selection. |
| `rd` | MEM/WB destination and forwarding/hazard checks. |
| `ctrl` | MEM memory, I/O, stack and interrupt controls; selected return/halt/write controls continue to WB. |
| `valid` | MEM request/side-effect qualification and forwarding/hazards. Reset/flush beat load, load beats interrupt consume, consume clears the slot once. |

#### MEM/WB

| Field | Last use and disposition |
|---|---|
| `data` | WB register data and forwarding; RET/RTI use low 12 bits as PC and bits 15:12 as flags. |
| `rd` | WB register-file destination and forwarding. |
| `reg_write` | WB register write and forwarding enable. |
| `is_ret_rti`, `is_rti`, `is_hlt` | One-shot return, flag restore and halt events at WB. |
| `valid` | WB commit and forwarding qualification. Reset/flush clear valid and `done`; load replaces the entry and clears `done`. |
| `done` | Separate one-shot bit: a held valid entry commits once, and a replacement load wins over the old commit. |

#### Shared `downstream_ctrl_t` fields

These fields pass through ID/EX1, EX1/EX2 and EX2/MEM. The record is not narrowed: the following consumers still need them.

| Field | Last use |
|---|---|
| `is_mem_read` | MEM data access; also hazard and forwarding readiness. |
| `is_mem_write` | MEM store request; EX1 selects store payload. |
| `io_read` | EX1 input sampling, MEM I/O and producer readiness. |
| `io_write` | EX1 selects output payload; MEM commits output. |
| `mem_addr_sel`, `mem_wdata_sel` | MEM address and write-data selection. |
| `sp_we`, `sp_addr_sel`, `sp_update_sel` | MEM stack control and pointer update. |
| `is_int` | MEM interrupt frame/vector control and serialization. |
| `is_ret_rti`, `is_rti`, `is_hlt` | MEM control and WB return, restore and halt events. |
| `reg_write` | Hazard/forwarding at each stage and WB register write. |
| `mem_to_reg` | MEM selection of the final WB data word. |

All five original boundaries used synchronous state updates and already retained payload on reset/flush rather than clearing wide data. The hold enable is necessary for a valid stalled entry. The trials allowed data to load on a simultaneous reset/flush and load, while retaining the original valid, control, consume and commit priorities. Data may differ only in an invalid slot; side effects remain qualified by validity and the existing fire/commit signals.

### Ranked experiments and results

Each row after the first is compared with the stated parent. The four deferred boundary trials were independent children of `pipe_idex_dataen_01`; rejected RTL was never integrated. All fits used 749 registers, 3 DSPs, 16 M10Ks and 131,072 RAM bits.

| Run | Change | ALMs | Δ ALMs | Setup ns | Hold ns | Decision |
|---|---|---:|---:|---:|---:|---:|---|
| `fwd_operand_share_01` | Accepted parent | 637 | — | 2.814 | 0.120 | Parent |
| `pipe_idex_dataen_01` | ID/EX1 wide payload load independent of reset/flush | 637 | 0 | 3.492 | 0.122 | **Keep for timing** |
| `pipe_idex_dataen_repeat_01` | Independent repeat of ID/EX1 | 637 | 0 | 3.492 | 0.122 | Reproduced |
| `pipe_ifid_dataen_01` | IF/ID packet payload on `packet_fire` | 637 | 0 | 3.492 | 0.122 | Reject: no gain |
| `pipe_ex1ex2_dataen_01` | EX1/EX2 payload and addresses on `load` | 640 | +3 | 3.860 | 0.120 | Reject: area |
| `pipe_ex2mem_dataen_01` | EX2/MEM payload and addresses on `load` | 640 | +3 | 4.132 | 0.118 | Reject: area |
| `pipe_memwb_dataen_01` | MEM/WB data on `load`, controls and `done` unchanged | 639 | +2 | 2.890 | 0.119 | Reject: area and timing |

Rank 1 assigns `pc`, `seq_pc`, `read_data1`, `read_data2` and full-width `w2` on `load` even if reset or flush also asserts. These are 120 declared bits; the 12-bit `pc` chain is unused and pruned. All other fields retain the original reset/flush/load priority, including the explicit `reg_write` reset. With `load=0`, the payload still holds. This is a timing-only win; the selected ID/EX1 entity estimate rose from 54.9 to 55.5 ALMs and the full design remained 637.

Rank 2 tested `w1`, `w2`, `pc` and `seq_pc` on packet admission. Rank 3 tested `payload`, `w2`, `base`, `pc` and `seq_pc`. Rank 4 tested `ls_addr`, `payload` and `seq_pc`. Rank 5 tested only the 32-bit WB data word and retained one-shot completion priority. Rank 2 gave no additional measured benefit; ranks 3–5 increased area. Their Quartus databases were deleted after retaining source, logs, fit/STA summaries and results.

### Regression and evidence

Each candidate passed 8 Python tests, every required ModelSim marker, both processor benches and its directed boundary test. The selected ID/EX1 test covers normal load, simultaneous flush/load and reset/load, no-load hold, reset without load and bubble load. The other directed tests covered admission/consume, load-over-consume and WB one-shot commit/RTI/forwarding. Each full Quartus compilation completed with 0 errors and 17 warnings; minimum CLK setup and hold slack stayed positive. Exact pin locations for 67 pins remain unassigned, so external I/O timing is incomplete. Repeating the same seed reproduces the fit; it does not establish timing across other seeds.

| Metric | Parent | Selected and every trial |
|---|---:|---:|
| Named cases equal | 132 | 132 |
| Cycles | 16,118 | 16,118 |
| Stalls | 7,263 | 7,263 |
| Hazards | 7,003 | 7,003 |
| Holds | 2,265 | 2,265 |
| Flushes | 1,020 | 1,020 |

The comparison checked each named case, not just totals. The selected [fit](../build/area/pipe_idex_dataen_01/build/processor/processor.fit.rpt), [STA summary](../build/area/pipe_idex_dataen_01/build/processor/processor.sta.summary), [performance](../build/area/pipe_idex_dataen_01/performance.json) and [repeat](../build/area/pipe_idex_dataen_repeat_01/) retain the evidence. Rejected runs are in `build/area/pipe_ifid_dataen_01`, `pipe_ex1ex2_dataen_01`, `pipe_ex2mem_dataen_01` and `pipe_memwb_dataen_01`.
