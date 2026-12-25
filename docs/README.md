# Design and verification

[Project home](../README.md) · [Simulation guide](SIMULATION.md) · [Validation record](reports/README.md)

## Design review

| Question | Reference |
| --- | --- |
| How does an instruction move through the six stages? | [Datapath and pipeline walkthrough](../RTL/README.md) |
| How are the 29 instructions encoded? | [Instruction formats and assembler](../assembler/README.md) |
| Which registers, flags and memory locations can change? | [Instruction control table](control-table.md) |
| What changed after Phase 1, and why? | [Design changes and register widths](design-decisions.md) |
| When does the processor stall, forward or flush? | [Hazards and recovery](HAZARDS.md) |

## Reproduce the results

1. [Run a supplied program](SIMULATION.md) and inspect the architectural signals.
2. [Run the regression](../tb/README.md) to check the ALU, register file, fetch, memory and integrated processor.
3. [Compile the FPGA project](reports/README.md) and compare the [Flow Summary](reports/flow-summary.png), [fitter output](reports/processor.fit.summary) and [timing summary](reports/processor.sta.summary).
