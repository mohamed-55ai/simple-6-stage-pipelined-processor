# Inside the six-stage pipeline

[Project home](../README.md) · [Phase 1 changes](../docs/design-decisions.md) · [Instruction encoding](../assembler/README.md) · [Run a waveform](../docs/SIMULATION.md) · [Validation record](../docs/reports/README.md)

This guide follows the integrated `processor_core` in [processor.vhd](processor.vhd) at revision `2a7d997`. The synthesis wrapper is `processor`. The testbench uses the core directly so it can observe register values, status and commit signals.

![Instructions flow through six stages. Recovery returns to IF, forwarding returns to EX1, and IF and MEM share a single RAM port.](../docs/assets/datapath.png)

## Follow a load through the core

In [integration.asm](../programs/integration.asm), R2 holds decimal 100 and R3 holds 77. The following three instructions write a word, read it back and immediately use it.

```asm
STD R3, 5(R2)
LDD R1, 5(R2)
ADD R4, R1, R3
```

| Boundary | Signal | What happens to the load |
| --- | --- | --- |
| [Fetch](if/fetch_stage.vhd) → [Decode](decode/id_stage.vhd) | `fd` | Fetch joins the header at word 12 and offset at word 13. |
| Decode → [EX1](execution/ex1_stage.vhd) | `dx` | Decode selects R2 as the base and R1 as the destination. The register file supplies operands using the DX source IDs. |
| EX1 → [EX2](execution/ex2_stage.vhd) | `xx` | Forwarding selects the newest base. EX2 adds the offset modulo 4,096 to form word address 105. |
| EX2 → [MEM](memory/mem_stage.vhd) | `xm` | The load requests the shared RAM port. The store has already written 77 at this address. |
| MEM → [WB](wb/wb_stage.vhd) | `mw` | The RAM response becomes the writeback value. The dependent ADD can now obtain 77 for R1 and produces 154. |

The [pipeline registers](pipeline/pipeline_registers.vhd) carry validity and control with each instruction. In EX2/MEM, the address field also holds a sequential PC for instructions such as CALL. The two uses have disjoint lifetimes.

## When instructions wait

| Condition | Action | RTL |
| --- | --- | --- |
| Multiple older instructions write the same source | Select the youngest matching producer, checking EX1/EX2, EX2/MEM and MEM/WB in that order. An unavailable match blocks use of an older value. | [Forwarding](execution/forwarding_unit.vhd) |
| A load feeds the next instruction | Hold the consumer in decode while the load data is unavailable. Insert a bubble when downstream stages can advance. | [Hazards](control/hazard_control.vhd) |
| A shift takes several cycles | Hold the front of the pipeline while the iterative shifter works. The busy signal prevents duplicate EX1 issue. | [Shifter](execution/alu.vhd) |
| SWAP needs two writes | Issue two phases and consume the instruction after phase two. A simulation assertion checks preservation of the original first operand. | [Core](processor.vhd) |
| INT, RET, RTI or HLT reaches decode | Wait for older work to clear and block younger issue behind the serializing operation. | [Hazards](control/hazard_control.vhd) |

### Shared memory timing

The [RAM](memory/unified_ram.vhd) performs one enabled read or write on a rising edge. During boot the [controller](memory/memory_controller.vhd) reads the reset vector. During execution, interrupt traffic or a data request takes priority over fetch. The controller registers the read owner alongside the RAM response. A data word therefore cannot be mistaken for an instruction when ownership changes.

### Prediction and recovery

The core instantiates [static_predictor](predict/branch_predictor.vhd). Conditional jumps follow the sequential PC. JMP and CALL select the target in W2. EX2 resolves the branch and redirects fetch on a mismatch. The [CCR](execution/ccr.vhd) uses bits 2, 1 and 0 for carry, negative and zero. A taken conditional branch clears the flag it tested.

The [recovery selector](control/recovery_select.vhd) gives reset priority. During normal execution, a WB return wins over a MEM redirect, which wins over EX2. This ordering preserves the oldest instruction's decision when multiple redirects coincide.

## Stack and interrupts

| Word address | Meaning | Target in the integration image |
| --- | --- | --- |
| `0x000` | Reset | `0x004` |
| `0x001` | External interrupt | `0x02A` |
| `0x002` | INT 0 | `0x026` |
| `0x003` | INT 1 | `0x028` |

The [stack](memory/stack_control.vhd) starts at `0xFFF` and grows downward. CALL saves the sequential PC. Interrupt entry saves a single word with zeroes in bits 31–16, the CCR in 15–12 and the resume PC in 11–0.

1. The [interrupt controller](memory/interrupt_controller.vhd) synchronizes the external input and latches a rising edge. It drains admitted work before servicing the request.
2. Entry pushes the frame, reads the vector and waits for the RAM response before redirecting fetch.
3. RTI restores the saved flags and PC. In the integration program, `SETC` precedes `INT 0`. The following `JC restored` checks that carry survived the handler.

## What to inspect in ModelSim

Start with [tb_processor](../tb/tb_processor.vhd). With `in_port = 0x29`, the two output commits must be `0x4D` and `0x2A`. At halt, SP returns to `0xFFF`. The bench also checks that the PC freezes and no additional stores or outputs commit.

For a dependency, inspect `fd.valid`, `hazard_stall`, `dx.valid`, `mem_done` and `mw.data` inside the DUT. The PERF monitor counts a cycle once if a hazard and a hold overlap, so adding the separate counters can overstate total stalls.
