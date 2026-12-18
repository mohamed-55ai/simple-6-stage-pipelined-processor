# Shift and forwarding results

Keep both changes. Compared with 9f08a0a, the fitted processor saved 15 ALMs (2.0%) with unchanged register count and simulation counters. The second saving is small and may vary with placement.

The later direct W2 shift-count isolation is a distinct follow-on from the combined Operand-B mux experiment below and records the accepted 655-to-641-ALM step; see [its full report](SHIFT_W2_ISOLATION.md). The subsequent 641-to-637-ALM forwarded-B reuse is documented in [the cumulative area report](AREA_REDUCTION_676_TO_641.md).

| Trial | Parent | ALMs | Change | Registers | Setup ns | Hold ns |
|---|---|---:|---:|---:|---:|---:|
| 38_light | reference | 748 | 0 | 750 | 3.347 | 0.121 |
| 43_shift | 38_light | 735 | -13 | 750 | 3.385 | 0.123 |
| 44_mux | 43_shift | 733 | -2 | 750 | 3.586 | 0.125 |

All fits used Quartus Prime Lite 20.1.1.720, Cyclone V 5CSEMA5F31C6, project defaults, 20 ns clock, 3 DSPs and 16 RAM blocks (131072 bits). Board I/O assignments and external constraints remain to be checked. Verify ranking separately with Lite 16.1.0.196.

## Changes

43 routes zero-distance shifts through the existing unchanged-A adder path. Counts 1 through 32 retain DSP product selection and carry. Larger counts return zero. EX1 still suppresses carry writes on zero shifts.

44 combines the immediate bit with the existing B forwarding selector for direct ALU operand selection. Store data and readiness retain the original producer priority. No additional stage or opcode changes were needed.

## Checks

The archived reference inputs matched the checkout before editing. ModelSim 2020.1 ran both trials against the archived 10.5b reference. Each passed eight Python tests and all required ModelSim markers including 6720 ALU vectors. A separate EX1 test in 44 checked all 256 combinations of producer validity, readiness, B use and immediate selection with distinct data values and matching register IDs.

Every one of 132 cases matched the original and its immediate parent individually.

| Counter | Reference | Shift | Shift + MUX |
|---|---:|---:|---:|
| Cycles | 16118 | 16118 | 16118 |
| Stalls | 7263 | 7263 | 7263 |
| Flushes | 1020 | 1020 | 1020 |
| Hazards | 7003 | 7003 | 7003 |
| Holds | 2265 | 2265 | 2265 |

## Reproduction

Use fresh labels. From 9f08a0a run `python verification/measure_area.py base_shift --jobs 0`. Apply only RTL/execution/alu.vhd and run `python verification/measure_area.py shift_only --jobs 0 --compare base_shift`. Add RTL/execution/ex1_stage.vhd and run `python verification/measure_area.py shift_mux --jobs 0 --compare shift_only`. Compare result.json separately. The local archive build/area/shift_mux.zip contains measured sources, summaries and logs. Copy mux_check.vhd and mux.do into the final run directory and run `vsim -c -do "do mux.do"` there after regression.
