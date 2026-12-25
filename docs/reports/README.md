# Validation record

[Project](../../README.md) · [Run the simulations](../SIMULATION.md) · [Hazard checks](../HAZARDS.md)

## FPGA implementation

The team captured this successful **Quartus Prime Lite 16.1.0 Build 196** compilation on 19 December 2026 for the static processor on `new_processor_2`. The repository uses the RTL and Quartus project files from [revision 300e6d7](https://github.com/mohamed-55ai/simple-6-stage-pipelined-processor/tree/300e6d769f6452958e9999207a9164df903c60f0).

![Original Quartus Flow Summary for the Cyclone V processor](flow-summary.png)

| Flow Summary field | Reported value |
| --- | ---: |
| Target | Cyclone V 5CSEMA5F31C6 |
| Logic utilization | **683 / 32,070 ALMs** |
| Registers | 857 |
| Block memory | 131,072 bits |
| DSP blocks | 0 |
| Pins | 67 |

The [QSF](../../quartus/processor.qsf) selects AREA optimization and the [SDC](../../quartus/processor.sdc) sets a 20 ns clock period. The screenshot records resource usage. It does not show compiler optimization settings or timing slack. Check **Flow Non-Default Global Settings** and **TimeQuest Timing Analyzer** when comparing builds.

### Reproduce the build

With Python, ModelSim and Quartus on PATH, run this command from the project root. Choose a fresh label for each run.

```powershell
python verification/measure_area.py submission
```

The [build script](../../verification/measure_area.py) copies the sources and trace fixture to `build/area/submission/`, runs Python and ModelSim, compiles the project and checks the programming file, timing and memory usage. Inspect **Compilation Report → Flow Summary** in the required Quartus release for the course measurement.

## Regression

- All 15 Python tests passed. The [trace test](../../verification/tests/test_example_traces.py) compares final registers, flags, SP, input count and the ordered OUT sequence with the reference model.
- All 12 top-level ModelSim runs completed with zero errors. Coverage includes 110,592 forwarding cases, 6,720 ALU vectors, 50 interrupt timings and 80 reset timings.
- A separate fetch comparison checked 5,144 packets against revision `36a5283`. A pipeline comparison checked 161 stress cases against the earlier submission build.
- ModelSim reported a return-index warning in `read_pair` and a Starter Edition design-size advisory for the combined component harness. See the [transcript excerpts](modelsim.txt).

## Example traces

The monitor reported completion for all five programs. The table uses the DUT's PERF cycle count. The monitor's DONE counter includes one additional observation cycle.

| Program | Cycles | IN reads | Final SP | Final flags |
| --- | ---: | ---: | --- | --- |
| OneOperand | 28 | 2 | `00000FFF` | `2` |
| TwoOperand | 53 | 2 | `00000FFF` | `4` |
| Memory | 46 | 4 | `00000FFF` | `0` |
| Branch | 111 | 7 | `00000FFF` | `0` |
| BranchPrediction | 212 | 0 | `00000FFF` | `0` |

These are observed traces. See the [self-checking benches](../../tb/) for assertions about processor behavior.
