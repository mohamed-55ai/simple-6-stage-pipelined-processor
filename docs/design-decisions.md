# Phase 1 design changes

[Project](../README.md) · [Instruction formats](../assembler/README.md) · [Control table](control-table.md) · [Pipeline walkthrough](../RTL/README.md) · [Verification](reports/README.md)

The six stages, 29 opcodes and single 4,096-word memory carry over from Phase 1. The integrated design changes where operands are read, when results become visible and how the pipeline responds to hazards. This comparison uses the Phase 1 instruction, register and hazard specifications and the [integrated processor](../RTL/processor.vhd).

![Six-stage datapath showing the shared memory port, forwarding and recovery paths](assets/datapath.png)

## Changes from the initial design

| Phase 1 proposal | Implemented behavior | Reason |
| --- | --- | --- |
| Pass two decoded operand values into EX1. | ID supplies source IDs and use bits. The [register file](../RTL/decode/id_stage.vhd) reads using the IDs in ID/EX1. | EX1 can use the current register values and select the youngest matching forward. |
| Carry a separate predicted address through the pipeline. | [Static prediction](../RTL/predict/branch_predictor.vhd) follows fall-through for JZ, JN and JC, and W2 for JMP and CALL. The core reconstructs the predicted PC from the direction bit. | Only two candidate addresses are needed. The optional counter predictor is outside the integrated path. |
| Assume a fixed one-cycle fetch stall for each memory conflict or extension word. | [Fetch](../RTL/if/fetch_stage.vhd) buffers replies, holds a two-word header until W2 arrives and issues only complete instructions. [Memory arbitration](../RTL/memory/memory_controller.vhd) prioritizes data and interrupt requests over fetch. | A buffered instruction can still advance. The delay depends on queue contents and RAM ownership. |
| Forward IN immediately and drive OUT in EX1. | EX1 samples IN, but dependent issue waits while the value is unavailable. EX1 forwards the OUT operand and [MEM](../RTL/memory/mem_stage.vhd) commits it on completion. | Consumers avoid stale input and a squashed OUT cannot change the port. |
| Exchange registers using a temporary word or two writes. | SWAP issues twice. The second phase bypasses the first phase's new value to recover the original F1. | Both writes use one writeback port. The core checks the recovered value in simulation. |
| Treat shifts like ordinary ALU operations. | The [iterative shifter](../RTL/execution/alu.vhd) advances four bits at a time and handles the remainder one bit at a time. Busy holds fetch, decode and EX1 issue. | Reusing the shift logic reduces combinational hardware at the cost of extra cycles for counts 1–31. See the [build results](reports/README.md). |
| Stop on HLT once execution reaches a safe point. | [Halt control](../RTL/control/halt_control.vhd) stops fetch early, cancels a wrong-path halt on recovery and freezes the core at WB. | Older instructions finish before the machine stops. |

## Pipeline register widths

The original register sheet allocated 614 bits. The five [VHDL record declarations](../RTL/Common/isa_pkg.vhd) now total **483 bits** including valid bits and embedded controls. These are interface widths. Quartus can remove unused fields, and its whole-device register count also includes state outside the pipeline.

| Boundary | Phase 1 bits | RTL bits | Data and control crossing the boundary |
| --- | ---: | ---: | --- |
| IF/ID | 103 | 91 | Two 32-bit words, two 12-bit PCs, prediction valid, direction and packet valid. |
| ID/EX1 | 174 | 164 | W2, source and destination IDs, use bits, PCs, prediction, ALU and downstream controls. The record retains two 32-bit read fields, but the core reads operands in EX1. |
| EX1/EX2 | 155 | 111 | One 32-bit payload for ALU, input, store or output data. Base and W2 each use 12 bits. Flags and control travel with the payload. |
| EX2/MEM | 109 | 77 | A 32-bit payload, destination, index and controls. LDD/STD use the address field for the effective address. CALL/INT reuse it for the return PC. The separate sequential PC field is tied to zero. |
| MEM/WB | 73 | 40 | One selected 32-bit word, a 3-bit destination and five single-bit controls including valid. |
| **Total** | **614** | **483** | **131 fewer declared bits** |

[Pipeline registers](../RTL/pipeline/pipeline_registers.vhd) use validity to distinguish a live instruction from a bubble. A held instruction keeps its place. A directed flush invalidates younger work, even if that work was waiting.

## Recovery and hazards

The [hazard controller](../RTL/control/hazard_control.vhd) prioritizes the oldest redirect. Reset clears the pipeline. During normal operation the first applicable row wins.

| Source | Next PC | Pipeline entries invalidated by the redirect |
| --- | --- | --- |
| WB return | Popped PC | IF/ID, ID/EX1, EX1/EX2, EX2/MEM |
| MEM interrupt | Vector target | IF/ID, ID/EX1, EX1/EX2 |
| EX2 conditional branch | Taken target different from fall-through | IF/ID, ID/EX1 |
| IF prediction | JMP or CALL target | Younger fetch words only |

For each source, [forwarding](../RTL/execution/forwarding_unit.vhd) checks EX1/EX2, EX2/MEM and MEM/WB in order. An unready younger match prevents an older value from winning. For example, a load followed by an ADD using the loaded register holds the consumer until the result is available. [Trace that dependency](../RTL/README.md#follow-a-load-through-the-core).

## Interrupts and return addresses

The reset vector is M[0], hardware IRQ uses M[1] and software INT uses M[2 + index]. The [interrupt controller](../RTL/memory/interrupt_controller.vhd) captures an external rising edge, drains admitted work, pushes a frame and reads the vector. The initial SP is `0xFFF` and the stack grows downward.

| Instruction at word A | Stack or return behavior |
| --- | --- |
| CALL | Save A + 2 because the target occupies W2. RET restores the saved PC. |
| INT 0 or INT 1 | Save A + 1 with the pre-interrupt flags. |
| Hardware IRQ | Save the resume PC at the drain boundary with the flags. |
| RTI | Restore PC from bits 11–0 and CCR from bits 15–12. The upper 16 frame bits are zero. |

The [integration bench](../tb/tb_processor.vhd) checks output order, stack balance, register values and halt behavior across a baseline run, 50 interrupt timings and 80 reset timings. The [simulation guide](SIMULATION.md) explains how to repeat these checks.
