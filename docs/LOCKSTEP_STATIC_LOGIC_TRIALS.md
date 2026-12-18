# Lockstep RAM and static-path logic-only trials | 18 December 2026

## Decision

Keep **`opt_fw_clean`** at **728 ALMs** and **832 registers**, down from the checked-out `pairs` baseline (**751 ALMs**, **901 registers**) and the uncommitted `fwbase` snapshot (**729 ALMs**, **841 registers**). This saves **23 ALMs (-3.06%)**, **55 combinational ALUTs (1,227 → 1,172)** and **69 registers (-7.66%)** relative to `pairs`, with **0 DSP blocks**, **0 MLAB bits**, **16 M10K blocks (131,072 block-memory bits)** and **+6.939 ns** setup slack (+0.693 ns vs `pairs`).

Only two synthesizable files changed relative to `pairs`:

- [RTL/memory/mem_stage.vhd](../RTL/memory/mem_stage.vhd): adds `g_lockstep_ram : boolean := false` (default preserves standalone buffered `data_access_control` for unit benches). When enabled inside `processor_core`, it removes the redundant `data_access_control` state/buffers and uses the RAM owner tag directly, guarded by simulation assertions (`check_slot`).
- [RTL/processor.vhd](../RTL/processor.vhd):
  1. Enables `g_lockstep_ram => true` on `memory_stage`.
  2. Forwards `ex2_data => xm.payload` directly in EX1 (load dependencies stall through EX2; IN already travels in `xm.payload`), guarded by a simulation assertion.
  3. Shares `xx.seq_pc` with the LDD/STD effective-address base (`ex1_base`) since only LDD/STD consume the EA base and never need `seq_pc` downstream.
  4. Exploits static prediction in EX2 (`branch_pc <= xx.w2`, `branch_redirect <= ex2_fire and taken when xx.branch_type /= BR_NONE and xx.w2 /= xx.seq_pc else '0'`), checked against `ex2_stage` in simulation.
  5. Selects `mw_next.data <= response when xm.ctrl.is_mem_read = '1' else xm.payload` directly in lockstep core mode.
  6. Feeds `fetch_prediction` as `candidate_seq_pc` with `pred_taken => '0'` into `memory_stage`, removing the redundant 12-bit `candidate_next_pc` mux inside `interrupt_controller`.

The gap to the 550-ALM logic-only target remains **178 ALMs**. By comparison, the historical DSP+MLAB build (`base01`) uses **587 ALMs**, 653 registers, 3 DSP blocks and 512 MLAB bits.

## Baseline and method

- Git metadata was unavailable in this workspace (`fatal: not a git repository: (NULL)`). Baseline source parity was verified by SHA-256 hash against `build/area/pairs/sources.json` (0 diffs across all `RTL/**/*.vhd` files).
- Tool versions: Python 3.13.7, ModelSim Intel FPGA Starter Edition 2020.1 (`vsim 2020.02`), Quartus Prime Lite 20.1.1 Build 720.
- Device & constraints: Cyclone V `5CSEMA5F31C6`, `OPTIMIZATION_TECHNIQUE AREA`, default seed (`1`), default parallelism (`--jobs 0`), `20 ns` `CLK` constraint, `programs/integration.mif`.
- Every candidate was built in a fresh isolated directory under `build/area/<label>/` using `verification.measure_area.snapshot` and `measure(folder, 0, parent_label)`. All runs enforced `dsp == 0`, `mlab_bits == 0`, `m10k == 16`, `bits == 131072` and non-negative setup/hold slack.

## Full processor results

| Trial | Parent | Change | ALMs | Δ ALMs | ALUTs | Regs | DSPs | RAM blocks | RAM bits | Setup ns | Hold ns | Decision |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `pairs` | — | Checked-out logic-only baseline | 751 | — | 1,227 | 901 | 0 | 16 | 131,072 | 6.246 | 0.124 | Baseline |
| `fwbase` | `pairs` | Lockstep RAM + `xm.payload` fwd + shared `seq_pc`/`base` | 729 | -22 | 1,183 | 841 | 0 | 16 | 131,072 | 6.018 | 0.131 | Intermediate |
| `opt_fw_static` | `fwbase` | Static EX2 redirect check | 731 | +2 | 1,180 | 835 | 0 | 16 | 131,072 | 6.409 | 0.124 | Combine |
| `opt_fw_ramwb` | `fwbase` | Direct `response` vs `xm.payload` WB mux | 740 | +11 | 1,181 | 838 | 0 | 16 | 131,072 | 5.814 | 0.118 | Combine |
| `opt_fw_both` | `fwbase` | `static` + `ramwb` | 734 | +5 | 1,178 | 832 | 0 | 16 | 131,072 | 6.021 | 0.124 | Combine |
| `opt_fw_nextpc` | `fwbase` | Pass `fetch_prediction` as `candidate_seq_pc` | 734 | +5 | 1,173 | 841 | 0 | 16 | 131,072 | 5.943 | 0.122 | Combine |
| **`opt_fw_clean`** | **`fwbase`** | **`nextpc` + `static` + `ramwb` (no `revshr`)** | **728** | **-1** | **1,172** | **832** | **0** | **16** | **131,072** | **6.939** | **0.121** | **Keep** |
| `opt_fw_share_b` | `fwbase` | Reuse `fwd_b_i` for `alu_b_i` | 729 | 0 | 1,183 | 841 | 0 | 16 | 131,072 | 6.018 | 0.131 | Tie (drop) |
| `opt_fw_rf_noeq` | `fwbase` | Direct `addr` inside kept RF pairs | 735 | +6 | 1,182 | 841 | 0 | 16 | 131,072 | 5.850 | 0.120 | Reject |
| `opt_fw_call_payload` | `fwbase` | Carry CALL `seq_pc` in `payload` | 739 | +10 | 1,203 | 839 | 0 | 16 | 131,072 | 5.674 | 0.127 | Reject |
| `opt_fw_alu_factor` | `fwbase` | Factor `shift_u >= 32` into stage 4 | 740 | +11 | 1,183 | 841 | 0 | 16 | 131,072 | 4.945 | 0.138 | Reject |
| `opt_fw_alu_revshr` | `fwbase` | Unidirectional reverse-SHR-reverse shifter | 747 | +18 | 1,138 | 841 | 0 | 16 | 131,072 | 6.904 | 0.128 | Reject (6-LUT) |
| `opt_fw_combo` | `fwbase` | `revshr` + `nextpc` + `static` + `ramwb` | 746 | +17 | 1,122 | 832 | 0 | 16 | 131,072 | 5.942 | 0.121 | Reject (6-LUT) |
| `opt_fw_combo_in` | `fwbase` | `combo` + ungated core `input_interface` | 746 | +17 | 1,124 | 832 | 0 | 16 | 131,072 | 6.570 | 0.138 | Reject (6-LUT) |
| `opt_fw_revshr_keep` | `fwbase` | `revshr` with kept `rev_in_s`/`rev_out_s` | 761 | +32 | 1,177 | 841 | 0 | 16 | 131,072 | 5.500 | 0.122 | Reject |

All deltas in the table are candidate minus named parent (`opt_fw_clean` vs `pairs` is **-23 ALMs**, **-55 ALUTs**, **-69 registers**).

## Regression

Every run above passed:

- Python unittest discovery: `8/8` tests (`OK`).
- ModelSim simulation: all `21/21` required markers in `verification/measure_area.py`, including both `tb_processor` and `tb_logic_program`, with zero errors/failures/fatal assertions.
- Per-case `performance.json` equivalence: `132/132` named cases matched `pairs` and `fwbase` identically (baseline, 50 IRQ injections, 80 reset injections, logic program).

| Metric | `pairs` | `opt_fw_clean` | Δ |
|---|---:|---:|---:|
| Cycles | 16,118 | 16,118 | 0 |
| Stalls | 7,263 | 7,263 | 0 |
| Flushes | 1,020 | 1,020 | 0 |
| Hazards | 7,003 | 7,003 | 0 |
| Holds | 2,265 | 2,265 | 0 |

## Rejected alternatives and limitations

- **Reverse-SHR-reverse (`opt_fw_alu_revshr`, `opt_fw_combo`, `opt_fw_combo_in`):** genuinely cut combinational ALUTs sharply (`1,183 → 1,138` alone, `1,122` combined; `-45` ALUTs in `alu:arithmetic` and `+0.886 ns` setup alone), but shifted the LUT histogram from packable 5-input functions to unshareable 6-input functions (`6-input`: `192 → 261/272/278`), increasing fitted ALMs (`746–747` vs `728`). Adding `keep` on `rev_in_s`/`rev_out_s` (`opt_fw_revshr_keep`) prevented beneficial merging and worsened area to `761 ALMs`.
- **Single-seed packing variance:** on a 2%-full Cyclone V, identical-ALUT netlists (`fwbase` vs `opt_fw_alu_factor`, both `1,183` ALUTs) varied by 11 ALMs (`729` vs `740`, recoverable ALMs `92` vs `129`).
- **Quartus warnings & version:** `opt_fw_clean` compiled with **0 errors** and **20 warnings**, including Critical Warning `169085` (67 pins lack exact location assignments). External I/O timing remains unverified. Submission ranking requires rebuilding on Quartus Prime Lite **16.1.0.196** (this machine has **20.1.1.720**).

## Files and next experiment

- Integrated workspace files (SHA-256 matched to `build/area/opt_fw_clean/sources.json`, 0 mismatches):
  - [RTL/memory/mem_stage.vhd](../RTL/memory/mem_stage.vhd)
  - [RTL/processor.vhd](../RTL/processor.vhd)
- Local evidence directory: `build/area/opt_fw_clean/` (`sources.json`, `python.log`, `simulation.log`, `performance.json`, `quartus.log`, `result.json`, `build/processor/processor.fit.rpt`, `processor.sta.summary`, `processor.sof`).
- **Key structural observation for reaching ≤ 550 ALMs without DSP/MLAB:** in `opt_fw_clean` (`1,172` ALUTs, `832` registers), `register_file` (`328` ALUTs, `~169` ALMs) + `alu` (`268` ALUTs, `~143` ALMs) + `forwarding_unit` (`82` ALUTs, `~53` ALMs) account for **678 ALUTs (~365 ALMs, ~50% of total)**. Meaningful progress toward 550 ALMs in logic-only mode requires attacking the 6-LUT count in the shifter, shrinking `register_file` read/mux logic, or reconsidering the DSP/MLAB constraint (which already fits at **587 ALMs** in `base01`).
