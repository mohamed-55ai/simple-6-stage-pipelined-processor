# Pipeline hazards and recovery

[Datapath](../RTL/README.md) · [Design changes](design-decisions.md) · [Testbenches](../tb/README.md)

The processor can hold an instruction, insert an empty slot or invalidate younger work. A hold preserves the instruction for a later cycle. A bubble lets older instructions advance while a consumer waits. A flush discards instructions on a path that will no longer execute.

## Data dependencies

The [forwarding unit](../RTL/execution/forwarding_unit.vhd) selects each EX1 operand independently. It considers only valid instructions that write the requested register. The youngest matching producer wins, even when its result is pending. R0 is writable and follows the same rules as R1–R7.

| Select | Source | When used |
| --- | --- | --- |
| 01 | EX1/EX2 | The immediately preceding producer has a ready result. |
| 10 | EX2/MEM | The matching instruction is in MEM and its payload is ready. |
| 11 | MEM/WB | The final selected word is available, including a completed load. |
| 00 | Register file | No older in-flight writer matches the operand. |

### Load followed by a dependent ADD

In [integration.asm](../programs/integration.asm), the following pair reads decimal 77 from word 105 and adds another 77.

```asm
LDD R1, 5(R2)
ADD R4, R1, R3
```

1. Decode recognizes R1 as a live input of ADD. A matching load in ID/EX1 or EX1/EX2 prevents issue.
2. The [hazard controller](../RTL/control/hazard_control.vhd) keeps the consumer in IF/ID. It inserts a bubble when the downstream stages can advance.
3. During a RAM wait the pipeline holds. After the response, the selected word reaches MEM/WB and can feed EX1. The [integration bench](../tb/tb_processor.vhd) checks R4 = `0x0000009A`.

IN captures the input in EX1. The current configuration also interlocks a dependent consumer until the sample becomes available. OUT and STD select forwarded data before it travels to MEM, so they use the latest source value.

### SWAP and multi-cycle shifts

SWAP issues two writes through the single register write port. In phase two, the [EX1 selector](../RTL/execution/ex1_stage.vhd) excludes the first phase's new value when recovering the original F1. The [SWAP bench](../tb/tb_swap_area.vhd) exercises the exchange and interrupt timing.

The [iterative shifter](../RTL/execution/alu.vhd) holds front-end admission and EX1 issue while busy. A directed flush cancels a wrong-path shift. Shift counts of 0, 32 and above 32 use the boundary cases directly.

## Shared memory and side effects

Fetch and MEM share one synchronous RAM port. The [arbiter](../RTL/memory/memory_controller.vhd) prioritizes boot during reset recovery, then interrupt or data traffic over fetch. Every accepted read records its owner. Fetch can consume buffered words while the port is busy and discards stale replies on a redirect.

The integrated [memory stage](../RTL/memory/mem_stage.vhd) uses the owner tag to complete the held load. Stack updates follow accepted transactions. The [output interface](../RTL/io/output_interface.vhd) prevents a held OUT from committing twice. [RAM ownership](../tb/tb_ram_tracker.vhd) and [memory and I/O](../tb/tb_memory_io.vhd) have separate directed tests.

## Control hazards

The [static predictor](../RTL/predict/branch_predictor.vhd) chooses the sequential PC for conditional branches and W2 for JMP and CALL. EX2 corrects a taken conditional branch when its target differs from fall-through. A returned PC in WB has priority over a MEM interrupt redirect, which has priority over an EX2 correction.

| Event | Recovery action |
| --- | --- |
| Conditional jump taken to another address | Invalidate IF/ID and ID/EX1 and restart fetch at the target. |
| Interrupt vector supplied by MEM | Also invalidate EX1/EX2. Interrupt entry has already saved the return PC and flags. |
| RET or RTI completes in WB | Also invalidate EX2/MEM. RTI restores the flags with the PC. |
| Wrong-path HLT | Cancel the early fetch stop. Only a WB halt persists until reset. |
| External IRQ arrives during execution | Latch the request, drain admitted instructions and save the resume PC at a complete instruction boundary. |

See the [recovery selector](../RTL/control/recovery_select.vhd), [halt control](../RTL/control/halt_control.vhd) and [interrupt PC tests](../tb/tb_irq_pc.vhd). The [processor bench](../tb/tb_processor.vhd) checks 50 IRQ timings and 80 reset timings. For waveform inspection, follow the [simulation guide](SIMULATION.md).
