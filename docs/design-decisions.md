# Design decisions

## Open specification questions

Confirm these with the TA and record the agreed behavior before implementing dependent logic.

- Instruction formats, opcodes, word counts and PC increments.
- Immediate and offset extension to 32 bits.
- CMP operand order and subtraction carry convention.
- SHR logical/arithmetic behavior, carry updates and large shift counts.
- Purpose of the fourth CCR bit.
- Shared memory ports, synchronous read timing and arbitration.
- Flag storage during interrupts and whether nesting is supported.
- Return address calculation for multiword CALL and INT instructions.
- Reset values, interrupt capture and HLT behavior in the pipeline.

## Decision record

For each decision, record the date, question, agreed behavior, rationale and affected modules. No ISA encoding or component interface has been finalized yet.
