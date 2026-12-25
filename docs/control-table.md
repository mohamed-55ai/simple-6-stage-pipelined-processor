# Phase 1 instruction control table

[Design changes](design-decisions.md) · [Assembler syntax](../assembler/README.md) · [Decoder](../RTL/decode/opcode_decoder.vhd) · [ISA package](../RTL/Common/isa_pkg.vhd)

W1 contains the opcode in bits 31–27, F1 in 26–24, F2 in 23–21 and F3 in 20–18. Bits 17–1 are reserved. Bit 0 selects the INT vector. W2 occupies the next 32-bit word when present. The sequential PC advances by the word count modulo 4,096.

Each F field below names the register it selects. A dash means no update in that column. The flags column describes writes to the condition register. Memory, I/O and redirects are shown separately from register writeback.

| Hex | Instruction | Words | Register write | Flags | Other effects |
| --- | --- | ---: | --- | --- | --- |
| 00 | NOP | 1 | — | — | — |
| 01 | HLT | 1 | — | — | Stop at WB |
| 02 | SETC | 1 | — | C = 1 | — |
| 03 | IN | 1 | F1 ← input sample | — | Sample in EX1 |
| 04 | OUT | 1 | — | — | Output ← F2 at MEM completion |
| 05 | NOT | 1 | F1 ← complement of F1 | Z, N | — |
| 06 | INC | 1 | F1 ← F1 + 1 | Z, N, C | — |
| 07 | MOV | 1 | F1 ← F2 | — | — |
| 08 | SWAP | 1 | F1 ← F2, F2 ← original F1 | — | Two issue phases |
| 09 | ADD | 1 | F1 ← F2 + F3 | Z, N, C | — |
| 0A | SUB | 1 | F1 ← F2 − F3 | Z, N, C | C records borrow |
| 0B | AND | 1 | F1 ← F2 AND F3 | Z, N | — |
| 0C | IADD | 2 | F1 ← F2 + W2 | Z, N, C | — |
| 0D | CMP | 1 | — | Z, N, C | Compute F1 − F2, C records borrow |
| 0E | SHR | 2 | F1 ← logical right shift by W2 | Z, N, C* | Zero fill |
| 0F | SHL | 2 | F1 ← left shift by W2 | Z, N, C* | Zero fill |
| 10 | PUSH | 1 | — | — | Write F2 at SP, then decrement SP |
| 11 | POP | 1 | F1 ← M[SP + 1] | — | Increment SP |
| 12 | LDM | 2 | F1 ← W2 | — | — |
| 13 | LDD | 2 | F1 ← M[F2 + W2] | — | Read RAM |
| 14 | STD | 2 | — | — | M[F2 + W2] ← F3 |
| 15 | JZ | 2 | — | Clear Z if taken | Jump to W2 if Z = 1 |
| 16 | JN | 2 | — | Clear N if taken | Jump to W2 if N = 1 |
| 17 | JC | 2 | — | Clear C if taken | Jump to W2 if C = 1 |
| 18 | JMP | 2 | — | — | Jump to W2 |
| 19 | CALL | 2 | — | — | Push sequential PC and jump to W2 |
| 1A | RET | 1 | — | — | Pop PC |
| 1B | INT | 1 | — | — | Push frame and load PC from M[2 + index] |
| 1C | RTI | 1 | — | Restore CCR | Pop frame and restore PC |

### Control details

- **Decode.** The 18 single-word and 11 double-word instructions use opcodes 00–1C. Reserved opcodes 1D–1F have no side effects. An invalid IF/ID entry disables writes.
- **Addressing.** The effective address uses the low 12 bits of the sum. Memory is word-addressed. The assembler emits the full W2 value. EX1 uses all 32 bits before EX2 receives the low 12 bits for addresses and targets.
- **Flags.** The [CCR](../RTL/execution/ccr.vhd) stores Z in bit 0, N in bit 1 and C in bit 2. Bit 3 stays zero. EX2 updates enabled flags only when the instruction fires and survives recovery.
- **Shift carry (C*).** A zero count preserves carry. Counts 1–32 use the last bit shifted out. Larger counts clear the result and carry. See the [EX1 enable logic](../RTL/execution/ex1_stage.vhd) and [shifter](../RTL/execution/alu.vhd).
- **Writeback.** The [memory stage](../RTL/memory/mem_stage.vhd) supplies load, pop and return data. The [core](../RTL/processor.vhd) selects a single word before MEM/WB. RET and RTI use the popped word for recovery and leave the general-purpose registers unchanged.
