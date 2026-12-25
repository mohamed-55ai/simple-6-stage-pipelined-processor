# Validation record

**Source** · `new_processor_2` at `2a7d9970cf32a6c9013d6d79a3a6ecc5a66df6ef`

Tests ran on a clean export of the committed hardware. The packaged examples and macro generator were added to that export for the program runs. See [reproduction steps](../SIMULATION.md).

## FPGA implementation

The [iterative shifter change](https://github.com/mohamed-55ai/simple-6-stage-pipelined-processor/commit/9299ac6f7fddb1f850720a2a6ce38f1ce15d84b4) reduced utilization from 710 to 684 ALMs under the AREA setting. The next two commits changed assembler support. The default optimization setting produced a different result of 711 ALMs.

The fresh build on 25 December 2026 used a separate project copy with one additional QSF assignment.

```tcl
set_global_assignment -name NUM_PARALLEL_PROCESSORS 1
```

Quartus completed with zero errors and 18 warnings. Critical warning 169085 covers all 67 pins without exact location assignments. The [fitter summary](processor.fit.summary) and [timing summary](processor.sta.summary) record this run.

| Metric | Quartus Prime Lite 20.1.1 · AREA |
| --- | ---: |
| Logic utilization | 680 / 32,070 ALMs |
| Registers | 857 |
| Block memory | 131,072 bits in 16 M10Ks |
| DSP blocks | 0 |
| Clock period | 20.000 ns |
| Minimum setup slack | +6.944 ns |
| Minimum hold slack | +0.119 ns |

Timing applies to the constrained clock. A complete board implementation also requires pin assignments and external I/O timing constraints.

## Regression

- The Python suite now runs 15 tests. The [trace comparison](../../verification/tests/test_example_traces.py) checks all five saved runs against the ISA model, including final registers, flags, SP, input count and the ordered OUT sequence.
- ModelSim completed all 12 top-level runs in the regression script with zero errors. Several runs contain multiple checks, including 110,592 forwarding cases and 6,720 ALU vectors.
- ModelSim warned about return bounds in `read_pair` at [register_file.vhd](../../RTL/decode/register_file.vhd#L47) and the Starter Edition design-size recommendation. Both warnings remain visible in the [transcript excerpts](modelsim.txt).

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
