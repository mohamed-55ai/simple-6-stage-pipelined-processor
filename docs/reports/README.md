# Validation record

[Project](../../README.md) · [Run the simulations](../SIMULATION.md) · [Hazard checks](../HAZARDS.md)

## FPGA implementation

The static processor targets the Cyclone V 5CSEMA5F31C6. The submitted [project](../../quartus/processor.qsf) leaves compiler optimization and parallelism at their defaults. The course specifies Quartus Prime Lite 16.1.0.196. The available installation was Lite 20.1.1 Build 720. Measurements below apply to that installation only.

![Flow Summary exported from the Quartus compilation database](flow-summary.png)

The image shows the Quartus Flow Summary panel exported with `write_report_panel` and captured in a browser. The [fitter summary](processor.fit.summary) and [timing report](processor.sta.summary) are the original text outputs.

| Metric | Default compilation |
| --- | ---: |
| Logic utilization | 711 / 32,070 ALMs |
| Registers | 857 |
| Block memory | 131,072 bits in 16 M10Ks |
| DSP blocks | 0 |
| Clock period | 20.000 ns |
| Minimum setup slack | +6.701 ns |
| Minimum hold slack | +0.122 ns |

Full compilation generated `processor.sof` with zero errors and 19 warnings. Critical warning 169085 covers the 67 unassigned pin locations. Timing applies to the constrained clock. Confirm board pin assignments and external I/O timing before programming hardware.

### Reproduce the build

With Python, ModelSim and Quartus on PATH, run this command from the project root. Choose a fresh label for each run.

```powershell
python verification/measure_area.py submission
```

The [build script](../../verification/measure_area.py) copies the sources and trace fixture to `build/area/submission/`, runs Python and ModelSim, compiles the project and checks the programming file, timing and memory usage. Inspect **Compilation Report → Flow Summary** in the required Quartus release for the course measurement.

## Regression

- All 15 Python tests passed. The [trace test](../../verification/tests/test_example_traces.py) compares final registers, flags, SP, input count and the ordered OUT sequence with the reference model.
- All 12 top-level ModelSim runs completed with zero errors. Coverage includes 110,592 forwarding cases, 6,720 ALU vectors, 50 interrupt timings and 80 reset timings.
- A separate fetch comparison checked 5,144 packets against revision `36a5283`. A pipeline self-consistency run checked 161 stress cases against the default compilation snapshot.
- ModelSim Starter Edition reported a design-size advisory for the combined component harness. See the [transcript excerpts](modelsim.txt).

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
