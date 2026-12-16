# Quartus settings comparison

Keep OPTIMIZATION_TECHNIQUE AREA. This synthesis setting saved 57 ALMs (7.78%) without RTL edits. The three placement and physical optimization trials did not reduce utilization. Each trial changed exactly one assignment from the verified 44_mux baseline at 726172a. No settings were stacked.

| Trial | Assignment | ALMs | Delta | Registers | Setup ns | Hold ns |
|---|---|---:|---:|---:|---:|---:|
| 44_mux | Balanced, default seed 1 | 733 | 0 | 750 | 3.586 | 0.125 |
| 45_pack | ALM_REGISTER_PACKING_EFFORT HIGH | 738 | +5 | 750 | 3.751 | 0.120 |
| 46_phys | PHYSICAL_SYNTHESIS_COMBO_LOGIC_FOR_AREA ON | 733 | 0 | 750 | 3.586 | 0.125 |
| 47_seed | SEED 2 | 739 | +6 | 750 | 3.536 | 0.124 |
| 48_area | OPTIMIZATION_TECHNIQUE AREA | 676 | -57 | 750 | 3.125 | 0.123 |

Quartus Prime Lite 20.1.1.720 targeted Cyclone V 5CSEMA5F31C6 with project defaults and the same 20 ns clock. All fits used 3 DSPs, 16 RAM blocks and 131072 block memory bits. The map report confirms Area. The ALU estimate fell from 138.9 to 113.5 ALMs. Hierarchy estimates depend on mapping and packing.

The selected build passed CLK timing at 50 MHz with 0.461 ns less setup margin and 0.002 ns less hold margin. It completed with zero errors and 18 warnings. Board pin assignments and external I/O constraints still require review. Recheck using the required Lite 16.1 ranking environment with the submitted QSF. This measurement does not establish unchanged maximum frequency.

## Regression

Each trial passed eight Python tests and all required ModelSim RTL markers. Every one of 132 cases matched 44_mux individually across all five counters, including 50 IRQ and 80 reset injections. These are RTL simulation results. Timing comes from static analysis.

| Counter | Baseline | Each trial | Change |
|---|---:|---:|---:|
| Cycles | 16118 | 16118 | 0 |
| Stalls | 7263 | 7263 | 0 |
| Flushes | 1020 | 1020 | 0 |
| Hazards | 7003 | 7003 | 0 |
| Holds | 2265 | 2265 | 0 |

## Repeat

From a clean copy of 726172a run `python verification/measure_area.py settings_base --jobs 0`. For each row start from the original quartus/processor.qsf and append `set_global_assignment -name` followed by the assignment in the table. Run `python verification/measure_area.py settings_trial --jobs 0 --compare settings_base` with a fresh label for each row. Inspect result.json and the map, fit, flow and timing reports. On the selected checkout Area is already enabled. Local evidence is in build/area/fitter_settings.zip. The final QSF uses LF line endings.
