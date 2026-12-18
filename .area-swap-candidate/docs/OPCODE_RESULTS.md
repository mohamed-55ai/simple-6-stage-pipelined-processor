# Opcode and decoder comparison | 16 December 2026

**Keep the existing encoding with trial 38.** Grouping RET and RTI, reusing branch_type_of and handling reserved codes in the default case removed repeated logic. The fit tied the original at 748 ALMs and 750 registers. Setup slack increased from 1.211 to 3.347 ns and hold slack decreased from 0.125 to 0.121 ns. Both meet the 20 ns clock. The assembler, opcode table and existing memory images remain compatible.

## Measured results

The reference is the verified full build of commit `477fe76`. Five isolated builds used Quartus Prime Lite 20.1.1.720, project defaults and the static processor targeting Cyclone V 5CSEMA5F31C6. Each used 3 DSP blocks and 16 M10Ks with 131,072 block memory bits. Delta is the full design ALM change relative to the parent. Decoder ALMs are hierarchical estimates.

| ID | Variant | Parent | ALMs | Delta | Registers | Decoder ALMs | Setup ns | Hold ns |
|---|---|---|---:|---:|---:|---:|---:|---:|
| 34 | Original | - | 748 | +0 | 750 | 12.3 | 1.211 | 0.125 |
| 35 | Grouped control assignments | 34 | 754 | +6 | 750 | 12.5 | 3.733 | 0.132 |
| 36 | Grouped encoding | 35 | 751 | -3 | 749 | 11.8 | 3.550 | 0.122 |
| 37 | ALU-aligned encoding | 35 | 757 | +3 | 749 | 11.8 | 3.665 | 0.124 |
| 38 | Small decoder cleanup | 34 | 748 | +0 | 750 | 12.2 | 3.347 | 0.121 |
| 39 | Grouped encoding on original decoder | 34 | 758 | +10 | 750 | 11.1 | 3.514 | 0.124 |

Trial 35 grouped unary, arithmetic and stack controls while retaining all opcode values. Trials 36 and 37 independently started from 35. Trial 36 placed two-word instructions at 16 through 26 inclusive. Trial 37 also aligned the low opcode bits with ALU controls where possible, including direction for shifts. Trial 39 applied the grouped map and length check to the original decoder. Its decoder estimate fell by 1.2 ALMs but the complete fit grew by 10 ALMs. None of the new maps improved the full design area over the original. Placement and packing can vary between fits.

## Encoding maps

Rows give the mnemonic at each decimal opcode. The experiments changed only the opcode field in instruction words. Both maps keep 29 through 31 reserved. Existing binaries must be reassembled before running on an alternate map.

| Code | Original and 35/38 | Grouped 36/39 | Aligned 37 |
|---:|---|---|---|
| 0 | NOP | NOP | NOP |
| 1 | HLT | HLT | HLT |
| 2 | SETC | SETC | MOV |
| 3 | IN | IN | NOT |
| 4 | OUT | OUT | INC |
| 5 | NOT | NOT | ADD |
| 6 | INC | INC | SUB |
| 7 | MOV | MOV | AND |
| 8 | SWAP | SWAP | SWAP |
| 9 | ADD | ADD | IN |
| 10 | SUB | SUB | SETC |
| 11 | AND | AND | OUT |
| 12 | IADD | RET | RET |
| 13 | CMP | CMP | CMP |
| 14 | SHR | PUSH | PUSH |
| 15 | SHL | POP | POP |
| 16 | PUSH | SHR | SHL |
| 17 | POP | SHL | SHR |
| 18 | LDM | LDM | LDM |
| 19 | LDD | LDD | LDD |
| 20 | STD | STD | STD |
| 21 | JZ | JZ | JZ |
| 22 | JN | JN | JN |
| 23 | JC | JC | JC |
| 24 | JMP | JMP | JMP |
| 25 | CALL | CALL | CALL |
| 26 | RET | IADD | IADD |
| 27 | INT | INT | INT |
| 28 | RTI | RTI | RTI |

## Verification

All five trials passed 8 Python tests and 14 ModelSim benches. Each run matched trial 34 independently for all five counters across integration, 50 IRQ positions, 80 reset positions and logic. Combined counts were 16,118 cycles, 7,263 stalled cycles, 1,020 flushes, 7,003 hazard cycles and 2,265 global holds. Stalls count overlapping causes once.

- A direct comparison checked all 29 decoder outputs and instruction length against the reference over 32 opcode values, two valid states and both SWAP phases (128 cases per trial).
- Reassembly of integration and logic preserved every operand, vector and second word. Instruction-by-instruction model checks matched mnemonics, PC, registers, SP, flags, output and write history across all 29 instructions.
- The existing fetch scoreboard consumed 269 packets in 512 cycles. The raw random-word comparison passed within each encoding. Its admission counts differ (5,144 original, 5,173 alternate) because the same bit patterns can have different instruction lengths. A separate 20,000-cycle comparison translated instruction headers only. Each trial then matched all 5,144 admitted packets and cycle-level fetch controls against the original.

## Reproduction

Run `python verification/measure_area.py repeat_decoder --jobs 0` with a fresh run name. Add `--compare 34_fifo` when the original baseline log is present. Local trial directories under `build/area/` are `34_fifo`, `35_decode`, `36_grouped`, `37_aligned`, `38_light`, `39_group_only`. The selected reports and programming file are in `build/area/38_light/build/processor/`. The local `opcode_trials.zip` includes the five trial snapshots, verification evidence and report summaries. The alternate encodings remain isolated.

The selected build completed with zero errors and 19 warnings. All 67 board pin locations and the external I/O timing constraints still require review. Confirm the official programs and ranking on the required Quartus Lite 16.1.0.196 release.
