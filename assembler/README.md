# Assembly and machine encoding

[Project home](../README.md) · [Assembler source](assembler.py) · [ISA package](../RTL/Common/isa_pkg.vhd) · [Examples](../programs/examples/)

The two-pass assembler resolves labels and emits a 4,096-word memory image. Run from the project root.

```powershell
python assembler/assembler.py programs/examples/Memory.asm -o Memory.hex --mif Memory.mif -l Memory.lst
```

Use the HEX file for simulation, the MIF for Quartus initialization and the listing to match instructions to addresses. For a ready-to-run ModelSim macro, follow the [simulation guide](../docs/SIMULATION.md).

## Instruction reference

Each opcode is five bits. The table lists hexadecimal opcodes in mnemonic order. A second word carries the immediate, shift count, offset or absolute branch target.

| Opcode | Mnemonic | Example | Words |
| --- | --- | --- | ---: |
| 00–02 | NOP, HLT, SETC | `SETC` | 1 |
| 03–06 | IN, OUT, NOT, INC | `IN R2` | 1 |
| 07–08 | MOV, SWAP | `SWAP R3, R5` | 1 |
| 09–0B | ADD, SUB, AND | `ADD R4, R1, R3` | 1 |
| 0C | IADD | `IADD R6, R6, 1` | 2 |
| 0D | CMP | `CMP R3, R4` | 1 |
| 0E–0F | SHR, SHL | `SHL R2, 3` | 2 |
| 10–11 | PUSH, POP | `PUSH R4` | 1 |
| 12 | LDM | `LDM R2, 100` | 2 |
| 13–14 | LDD, STD | `STD R3, 5(R2)` | 2 |
| 15–19 | JZ, JN, JC, JMP, CALL | `JZ good` | 2 |
| 1A–1C | RET, INT, RTI | `INT 1` | 1 |

## First word

| Bits | 31–27 | 26–24 | 23–21 | 20–18 | 17–1 | 0 |
| --- | --- | --- | --- | --- | --- | --- |
| Field | Opcode | F1 | F2 | F3 | Reserved, zero | INT index |

For `ADD R4, R1, R3`, the assembler packs opcode `0x09`, F1 = 4, F2 = 1 and F3 = 3 into `0x4C2C0000`. Find this word at address `0x00E` in [integration.hex](../programs/integration.hex).

OUT and PUSH use F2 for the source. STD places the base in F2 and the value register in F3. For example, `STD R3, 5(R2)` emits `0xA04C0000` and `0x00000005`. LDD uses F1 for its destination and F2 for the base.

## Source conventions

- Write labels as `start:`. Use `.ORG` to choose a word address and `.WORD` to place data. Comments begin with `#`, `;` or `//`.
- A standalone hexadecimal data word switches unprefixed numbers throughout the file to hexadecimal. In ordinary directive-based programs, unprefixed numbers are decimal. Use `0x` for clarity, especially when a data word looks like a mnemonic such as `0xADD`.
- Words 0–3 hold vectors. Code starts at 4 by default. The assembler reserves the highest 16 words for the stack unless overridden.
- The default immediate range is −32,768 through 65,535. Shift counts are nonnegative. Consult the [course-format tests](../verification/tests/test_course_assembler.py) for rejected inputs.
