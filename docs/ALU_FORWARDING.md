# ALU and forwarding trials | 16 December 2026

The selected static processor uses **769 ALMs and 786 registers**. The ALU saved 15 ALMs (1.9%) from the 784-ALM baseline. Forwarding kept the same area and improved measured setup slack from 2.403 to 2.775 ns. Both ports now share one priority rule.

## Full processor results

Quartus Prime Lite 20.1.1.720 targeted Cyclone V 5CSEMA5F31C6 with project defaults and the same 20 ns clock. The baseline report was reused after checking its source hashes against commit `1c104c0`. Each alternative used a fresh build folder. Compare each row with its parent. All fits used 786 registers, 3 DSPs and 16 M10Ks (131,072 memory bits).

| Trial | Parent | Change | ALMs | Delta | Setup ns | Hold ns |
|---|---|---|---:|---:|---:|---:|
| 25_index_retry | - | Baseline | 784 | 0 | 2.625 | 0.125 |
| 26_logic | 25 | Masked AND path for logic operations | 779 | -5 | 3.326 | 0.124 |
| 27_alu_paths | 25 | Shared adder for logic and arithmetic | 769 | -15 | 2.403 | 0.122 |
| **28_forward** | 27 | **Select producer before routing data and readiness** | **769** | **0** | **2.775** | **0.123** |
| 29_forward_enable | 27 | Shared write enables with direct priority selection | 775 | +6 | 3.871 | 0.124 |

Trial 27 feeds the logic result into the existing adder with zero as its other input and no carry-in. INC, ADD and SUB keep their arithmetic behavior, including unsigned borrow for SUB. The DSP shifter is unchanged. Trial 28 selects EX1, EX2, WB or the register file independently per port. A younger matching producer blocks older matches even when its result is pending. This keeps data and readiness from the same source. The area tie was resolved in favor of the single shared procedure and improved setup margin. Trial 29 had more slack but cost six more ALMs.

## Verification

All five versions passed eight Python tests and the ModelSim suite. The expanded forwarding check was also run on the baseline and both ALU variants in separate simulation folders. It covers 110,592 combinations of two source patterns, 27 destination patterns and 2,048 settings of use, valid, write and ready bits. Both ports are checked against an oldest-to-youngest reference. The tests include R0, simultaneous matches, unused operands and unready producers. The suite also covers 6,720 ALU vectors and 2,048 register-file cases.

Every case matched the reference individually for cycles, stalled edges, hazard signals, global holds and IF/ID flushes. Stalls count overlapping causes once.

| Program | Runs | Cycles per run | Stalls per run | Flushes per run |
|---|---:|---:|---:|---:|
| Integration | 1 | 115 | 51 | 7 |
| IRQ positions | 50 | 132-139 | 59-63 | 9 |
| Reset positions | 80 | 115 | 51 | 7 |
| Logic | 1 | 49 | 9 | 3 |
| **Totals** | **132** | **16118** | **7263** | **1020** |

Run `python verification/measure_area.py repeat --jobs 0` with a fresh label. Append `--compare 25_index_retry` when that local baseline log is available. The selected build is in `build/area/28_forward/`. Its reports, simulation log and performance.json are local artifacts.

The selected compilation completed with zero errors and 19 warnings. Pin locations for all 67 pins and external I/O constraints still need board validation. The 50 MHz constrained clock passed. Repeat the fit on the course release 16.1.0.196 and verify the official programs before ranking.

## One-hot data mux experiment | 16 December 2026

A matched Quartus Prime Lite 25.1 experiment replaced the encoded source select plus `case` data mux with one-hot winner masks and a masked-OR mux for each operand. The parent is the current working tree with the existing 3-bit interrupt FSM encoding. Both fits targeted Cyclone V 5CSEMA5F31C6, used the same 20 ns SDC and integration MIF, and ran the fitter with one worker.

| Trial | Change | ALMs | Δ ALMs | Registers | Forwarding-unit ALMs needed | Forwarding combinational ALUTs | DSP | RAM blocks |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Parent | Encoded select and case mux | 744 | 0 | 748 | 52.3 | 82 | 3 | 16 |
| Rejected | One-hot masked-OR data mux | 836 | +92 | 748 | 101.8 | 201 | 3 | 16 |

Questa 2025.2 passed the 110,592-case forwarding regression for the candidate when run directly at 1 ps resolution. The top-level regression script launches nested simulator sessions without carrying the outer time resolution, so it is not a valid way to run this bench at 1 ps. The candidate was rejected on area; the original forwarding RTL was restored.

## Shared eligibility experiment | 16 December 2026

A second isolated trial factored each producer's `valid AND regwrite` condition into one signal shared by both operand paths. Questa 2025.2 passed the same 110,592 directed forwarding cases at 1 ps resolution. Quartus Prime Lite 25.1 reported the same **744 full-design ALMs**, **748 registers**, **52.3 direct forwarding-unit ALMs needed** and **82 forwarding-unit combinational ALUTs** as the parent. The factoring was rejected because it added source complexity without reducing area; the original RTL is restored.
