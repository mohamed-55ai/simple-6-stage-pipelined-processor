# Pipeline address optimizations | 16 December 2026

## Controlled comparison

Quartus Prime Lite 20.1.1.720 targeted Cyclone V 5CSEMA5F31C6 with a 20 ns clock. Each isolated build used one Quartus worker, the same MIF and the same simulation counters. The baseline uses the datapath from `2dc654b` with the monitor added. Its results match [trial 10](AREA_RESULTS.md).

| Trial | Datapath | ALMs | Change | Registers | Change | Setup ns | Hold ns |
|---|---|---:|---:|---:|---:|---:|---:|
| 12_before | Baseline | 985 | 0 | 1067 | 0 | 5.533 | 0.122 |
| 13_prediction | Predicted PC compression (`8539ce2`) | 978 | -7 | 1034 | -33 | 5.239 | 0.121 |
| 14_shared | Shared EX2/MEM address (`ca65135`) | 975 | -3 | 1022 | -12 | 5.483 | 0.097 |

Both changes together saved 10 ALMs and 45 registers. All builds used 16 M10Ks with 131,072 memory bits. The constrained clock passed at 50 MHz. Slack changed, so the measurements do not establish identical maximum frequency.

### Project defaults

Compare these separately because Quartus parallelism affects fitting. Trial 11 is the prior default build. Trial 16 repeats the intermediate design with project defaults. Trial 15 measures both changes. Rows follow design order.

| Trial | ALMs | Registers | Setup ns | Hold ns |
|---|---:|---:|---:|---:|
| 11_default | 977 | 1067 | 5.371 | 0.123 |
| 16_prediction_default | 971 | 1034 | 5.847 | 0.122 |
| 15_default | 985 | 1022 | 5.712 | 0.132 |

For an ALM-first submission using project defaults, the best measured choice is prediction compression alone at `8539ce2`. It saved 6 ALMs and 33 registers. Address sharing then added 14 ALMs and saved another 12 registers. Both changes are retained in `ca65135` for the lowest register count.

Under project defaults, ALMs increased by 8 while registers fell by 45. For an ALM-first ranking, the default fit regressed. The single-worker fit saved area at both steps. Project settings remain unchanged.

Trial 15 completed with zero errors and 18 warnings. The hazard monitor is simulation-only, so Quartus reports its input as unused. The 67 pins still need exact board locations and external I/O timing constraints remain incomplete. Repeat on the course release 16.1.0.196 before grading.

## Datapath changes

1. Fetch and interrupt tracking keep the immediate prediction. IF/ID, ID/EX1 and EX1/EX2 carry the direction and validity. EX2 rebuilds the followed address from the W2 target or sequential PC. This relies on the current predictors having only those two choices.
2. EX2 selects the return PC for CALL and software INT, or the effective address for LDD and STD. One 12-bit field crosses EX2/MEM. Stack addressing and external IRQ resume tracking stay separate.

## Regression results

All five new trials passed eight Python tests and twelve ModelSim benches, including 6,720 ALU vectors. The fetch scoreboard consumed 269 packets in each run. The table shows the same measurements for all five trials. Every case matched individually, including the IRQ positions summarized as ranges.

| Program | Runs | Cycles per run | Stalled cycles | Hazard | Global hold | IF/ID flush |
|---|---:|---:|---:|---:|---:|---:|
| Integration | 1 | 115 | 51 | 51 | 15 | 7 |
| IRQ positions | 50 | 132-139 | 59-63 | 51-58 | 21 | 9 |
| Reset positions | 80 | 115 | 51 | 51 | 15 | 7 |
| Logic | 1 | 49 | 9 | 9 | 0 | 3 |
| Total | 132 | 16118 | 7263 | 7003 | 2265 | 1020 |

Counters sample rising edges after the last reset through the edge that commits HLT. They exclude reset warmup and post-halt checks. A stalled edge asserts hazard_stall (RAW or serialization) or disables ID/EX1 advance (memory hold or interrupt busy). Overlap counts once. Flush counts edges with flush_fd asserted. These checks cover the supplied programs.

## Repeat the comparison

From the repository root, measure a reference before editing, then run the second command after the change. Use unique labels. Both revisions need the counters introduced in `8539ce2`.

```sh
python verification/measure_area.py reference
python verification/measure_area.py candidate --compare reference
```

Add `--jobs 0` to both commands to compare project defaults. The script checks all five counters per completed run before compiling. Each local `build/area/<label>/` contains `performance.json`, `result.json`, logs and the Quartus reports in `build/processor/`.
