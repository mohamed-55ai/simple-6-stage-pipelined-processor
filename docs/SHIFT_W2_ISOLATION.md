# Direct W2 shift-count isolation | 18 December 2026

## Decision

Keep the direct shift-count path. Against the verified 655-ALM parent `data_ex1_swap_01`, the candidate uses 641 ALMs (-14), with the same 749 registers, 3 DSPs, 16 RAM blocks and 131,072 memory bits. All 132 named performance cases match exactly. Minimum setup slack improves by 0.285 ns; minimum hold slack drops by 0.008 ns but remains positive at 0.118 ns.

## Baseline and method

The parent is commit `0e6b6a1acebe54dbdb16b3da71326d23c7180ffe` on `optimization/area-655-alms`. Before editing the snapshot, all seven measured input directories matched the accepted parent snapshot: `RTL`, `tb`, `programs`, `sim`, `assembler`, `verification` and `quartus`. The parent logs, performance file, successful fit, SOF and STA summary were present.

Tools were Python 3.12.10, ModelSim 2020.1 and Quartus Prime Lite 20.1.1 Build 720. The fitter target was Cyclone V `5CSEMA5F31C6`, the CLK constraint was 20 ns, seed 1 and project-default parallelism (`--jobs 0`). Quartus was installed at `C:\intelfpga_lite\20.1\quartus\bin64` but was not initially on PATH; the process PATH was configured. TEMP and TMP both resolved under C:.

The experiment used fresh isolated copies made with `verification.measure_area.snapshot`, then the equivalent prepared-snapshot API `measure(candidate, 0, "data_ex1_swap_01")` described in AGENTS.md Section 5. The first label, `shift_w2_iso_01`, passed Python, ModelSim and all 132 comparisons, but Quartus stopped before fitting because it rejected the workspace path containing spaces. Its logs were retained. A fresh sibling, `shift_w2_iso_02`, completed a full fit with the initial 48 directed ALU cases. I then expanded the directed set with additional large values and EX1 carry-enable assertions and ran a new full snapshot, `shift_w2_iso_03`; the results below are from this final run. Quartus used temporary `R:`, mapped to this repository's `build/area` directory on C:. This is only a path alias; no build or scratch data was placed on another volume.

## Prior-trial distinction and RTL change

The earlier [43/44 shift-mux trials](SHIFT_MUX_RESULTS.md) are related but not the same experiment. Trial 43 changed zero-count ALU behavior while preserving the DSP shift mapping. Trial 44 combined the immediate-source bit with the forwarding selector to form the existing Operand-B mux. Neither introduced an independent shift-count input to the ALU. This trial keeps that Operand-B mux for arithmetic, logic and other operations, while routing W2 directly to a dedicated ALU shift-count input.

In [ex1_stage.vhd](../RTL/execution/ex1_stage.vhd#L123), W2 continues to enter the ALU separately as the shift-count input. The later accepted forwarding follow-up replaces the raw-source ALU-B mux with shared `fwd_b_i` plus the immediate W2 bypass at [line 122](../RTL/execution/ex1_stage.vhd#L122). In [alu.vhd](../RTL/execution/alu.vhd#L44), the ALU adds the 32-bit `shift_amount` port. The shift branch uses that value for zero detection, the greater-than-32 check and the five-bit index at [lines 74–94](../RTL/execution/alu.vhd#L74); non-shift arithmetic and logic continue to use `operand_b`.

Keeping all 32 W2 bits preserves large-count behavior and avoids aliasing values whose low five bits happen to equal a legal count. A shift count of zero returns A and produces ALU carry zero. EX1's existing `en_c_eff` still suppresses the architectural carry write for a zero W2 shift. Counts 1–32 retain the existing multiplier/DSP calculation, direction-dependent index and carry from product bit 31. Counts above 32, including 33 and large values, produce zero with carry zero.

## Full processor results

The setup/hold columns show minimum CLK slack across the reported corners. Deltas are candidate minus parent.

| Trial | Parent | ALMs | Δ ALMs | Registers | DSPs | RAM blocks | RAM bits | Setup ns | Hold ns | Cases equal | Decision |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `data_ex1_swap_01` | 655 parent | 655 | 0 | 749 | 3 | 16 | 131,072 | 2.780 | 0.126 | Reference | Parent |
| `shift_w2_iso_03` | `data_ex1_swap_01` | **641** | **-14** | 749 | 3 | 16 | 131,072 | 3.065 | 0.118 | 132/132 | **Keep** |

The fit completed with 0 errors and 18 warnings, produced `processor.sof`, and had zero design-wide TNS. Required RAM and DSP usage are unchanged. The 18 warnings include missing exact pin assignments for all 67 top-level pins, so external I/O timing remains incomplete. The overall setup slack improves; this result does not claim that the shift path is the global critical path or infer a new maximum frequency from one fit.

## Regression and directed shift checks

The copied parent and candidate `performance.json` objects are equal for all 132 named cases, field by field: cycles, stalls, hazards, holds and flushes. Their exact aggregate values are:

| Counter | Parent | Candidate | Δ |
|---|---:|---:|---:|
| Cycles | 16,118 | 16,118 | 0 |
| Stalls | 7,263 | 7,263 | 0 |
| Hazards | 7,003 | 7,003 | 0 |
| Holds | 2,265 | 2,265 | 0 |
| Flushes | 1,020 | 1,020 | 0 |

The candidate passed all 8 Python tests, all 15 existing ModelSim markers plus the new required `PASS tb_shift_w2_boundaries` marker, both processor benches, and a successful full Quartus fit. The ALU bench retains its 6,720 existing equivalence vectors and adds 72 independent direct-count cases: both SHL and SHR, four data patterns, and counts 0, 1, 31, 32, 33, 64, 65,536, `0x7FFFFFFF` and `0xFFFFFFFF`. For each directed shift, Operand-B is deliberately set to the bitwise inverse of the separate shift count; the reference checks result, carry, negative and zero flags. An ADD check gives Operand-B and shift amount different values and confirms that the arithmetic result still uses Operand-B. EX1-level checks also cover SHL/SHR result and carry behavior at counts 0, 1, 31, 32, 33 and a large count; they assert that count zero suppresses the architectural carry write and nonzero counts enable it.

The checks are in [tb_alu_equivalence.vhd](../tb/tb_alu_equivalence.vhd#L17) and [tb_alu_forward.vhd](../tb/tb_alu_forward.vhd#L18). The new ModelSim marker is required by [measure_area.py](../verification/measure_area.py#L17).

## Evidence and repository state

The final tested snapshot is `build/area/shift_w2_iso_03`; it contains the exact sources, logs, result JSON, full fit, SOF and STA reports. The checkout's seven measured input directories were hash-compared to that snapshot after integration and matched exactly. The failed-before-fit `shift_w2_iso_01` retains its RTL snapshot and logs; its generated simulator work library was removed. The temporary R: alias was removed after fitting. `Get-PSDrive C` reported about 8.23 GiB free after Quartus completed.

This result is consolidated with the earlier accepted area steps in [AREA_REDUCTION_676_TO_641.md](AREA_REDUCTION_676_TO_641.md).
