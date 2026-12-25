# Member 2 — Detailed Work Summary

This file documents Member 2's RTL, assembler, tests, and integration work in the shared project. It does not claim ownership of Member 4's memory/interrupt modules or other members' Fetch/Execute modules.

## 1. Shared ISA package — `isa_pkg.vhd`

Member 2 prepared the common definitions used by the processor modules:

- Architectural widths and types: 32-bit words, 12-bit physical addresses, 5-bit opcodes, 3-bit register IDs, 4-bit CCR, and eight general-purpose registers.
- The opcode constants and W1 field positions: opcode `[31:27]`, F1 `[26:24]`, F2 `[23:21]`, F3 `[20:18]`, and INT index bit `[0]`.
- Control encodings for ALU operations, branch types, forwarding, memory selection, stack updates, writeback, and recovery source IDs.
- Shared pipeline record types and bubble values for IF/ID, ID/EX1, EX1/EX2, EX2/MEM, and MEM/WB.
- Helper functions for extracting the opcode/register/index fields, determining instruction length, and identifying legal/reserved opcodes.
- Record sizing was reconciled to the Phase 1 inventory: 614 total pipeline bits, including 174 bits for ID/EX1 and 155 bits for EX1/EX2. `use_a/use_b` go directly from ID to the hazard unit rather than being stored again; no separate `is_uncond` bit is added to the pipeline records.

The one-bit B-source selector follows the supplied datapath drawing: `0` selects F2 and `1` selects F3.

## 2. Decode, operand selection, and registers

### `opcode_decoder.vhd`

- Decodes valid instructions into ALU, flag-write, memory, stack, I/O, branch, writeback, swap, and source-use controls.
- Uses safe defaults for invalid entries and reserved opcodes.
- Generates source-use flags so the hazard unit can distinguish a field that names a register from a field that is merely present in W1.
- Implements the two control phases of SWAP: phase 0 reads its operands; phase 1 writes the other destination without requesting fresh register reads.
- Sets OUT/PUSH to read the selected B operand from F2. STD reads its base from F2 and store data from F3, matching the current decoder, selector, and drawing conventions.
- INT leaves pipeline memory/stack controls inactive because interrupt entry is handled by the MEM/interrupt controller.

### `operand_selectors.vhd`

- Extracts F1/F2/F3 from W1 and selects the actual A source, B source, and destination register IDs.
- A selects F2 or F1; B selects F2 or F3 with the one-bit drawing selector.
- Routes the selected source IDs and use flags to the register file and hazard/forwarding interfaces.
- Selects F2 as SWAP's phase-1 destination.

### `register_file.vhd`

- Implements eight 32-bit registers, two combinational read ports, and one clocked write port.
- Implements independent write-through bypass from WB to both ID read ports when a read and write address match in the same cycle.
- Treats R0 as an ordinary writable register; reset clears the register array.

### `swap_controller.vhd` and `id_stage.vhd`

- `swap_controller.vhd` tracks SWAP phase and distinguishes issuing a micro-operation (`micro_fire`) from consuming the whole IF/ID instruction (`id_consumes`). Phase changes only when issue is accepted; reset or kill returns it to phase 0.
- `id_stage.vhd` connects the decoder, operand selectors, register file, and swap controller. It creates the ID/EX1 input and exposes valid/use/source information needed by Fetch and the hazard unit.

## 3. Pipeline registers

- `id_ex1_register.vhd` stores the ID/EX1 record. Its priority is reset, flush, load, then hold. Flush clears Valid without needlessly clearing the payload; loading a bubble uses `d.valid = '0'`.
- `mem_wb_register.vhd` stores the MEM/WB record and a separate `committed` bit. Reset/flush clear validity and completion state; a replacement occupant clears the old completion state; a held occupant retains its payload and is marked committed after its one-shot event.

## 4. Writeback and processor control

### `writeback.vhd` and `wb_stage.vhd`

- Selects ALU result or loaded data according to MemtoReg and provides the destination register ID.
- Defines one-shot `WB_Commit` from Valid, not-yet-committed, reset, and kill conditions.
- Produces `RF_WE`, return/RTI/HLT events, forwarding-valid, return PC, and RTI flags.
- Keeps forwarding payload available while a MEM/WB occupant is held, even after its side effect has committed.
- `wb_stage.vhd` wires the MEM/WB register to the writeback logic.

### `recovery_select.vhd`

- Chooses one recovery request and target from reset, WB return/RTI, MEM interrupt/vector recovery, and EX2 branch recovery.
- Applies the priority Reset > WB > MEM > EX2, and reports when younger MEM/EX2 requests were suppressed by an older winner.
- Selects a winner; Fetch applies its target and the hazard unit coordinates directed flushes.

### `halt_control.vhd`

- Stops Fetch early when a live HLT reaches ID while allowing older instructions and HLT to drain.
- Cancels early halt when an older recovery kills the HLT.
- Sets persistent final halt only from the committed WB HLT event; reset clears it.

### `processor.vhd`

- Connects the available Member 2 ID, pipeline-register, WB, halt, and recovery modules.
- The current top also instantiates temporary Fetch, EX/MEM, and HDU placeholders. Therefore this integration shell is useful for interface/smoke work but does not represent the complete processor until the real peer modules replace those placeholders.

## 5. Python assembler — `assembler.py`

The assembler is a separate Python deliverable; it is not compiled by ModelSim. The reviewed Member 2 version provides:

- Two-pass assembly with labels, case-insensitive mnemonics, comments, `.ORG`, `.WORD`, and R0–R7 register syntax.
- W1/W2 encoding for the supported opcode set, plus `.hex`, listing, and optional Quartus `.mif` output.
- 4096-word image layout, vector-area protection, configurable stack reservation, immediate range checks, and diagnostics for invalid operands/labels/overlaps.
- Branch/CALL target checks for code instruction starts outside reserved vector/stack regions.
- Field placements consistent with the RTL: OUT/PUSH source in F2; LDD destination/base in F1/F2; STD data/base syntax `STD Rdata,offset(Rbase)` encoded with F1=0, base F2, data F3; three-register ALU instructions use F1/F2/F3.

The assembler was not included in the latest flat `Test` folder inventory. Include it in the repository if the team is delivering this separate Member 2 tool.

## 6. Member 2 testbenches

- `tb_decode_rf.vhd` — checks all opcode control rows and both SWAP phases, selected register IDs, RF reads/writes and WB-to-ID bypass, SWAP issue/consumption, and ID/EX1 load/hold/flush behavior.
- `tb_writeback_halt.vhd` — checks WB selection and one-shot commit/events, retained forwarding payload, recovery priority, and early/final halt behavior.
- `tb_top_smoke.vhd` — connects the available top-level Member 2 logic through placeholders for a limited smoke program. It is not a full-system correctness test.
- `tb_member4_opt_b.vhd` is a Member 4 regression testbench, not a Member 2-owned testbench.

## 7. Ownership boundary for the shared `Test` folder

The following files in the latest inventory are **not Member 2 implementations**:

- Member 4: `data_access_control.vhd`, `frame_vector_path.vhd`, `hazard_control.vhd`, `input_interface.vhd`, `interrupt_controller.vhd`, `mem_stage.vhd`, `output_interface.vhd`, and `stack_control.vhd`.
- Other-member placeholders: `fetch_placeholder.vhd` (Member 1), `ex_mem_placeholder.vhd` (Members 3/4), and `hdu_placeholder.vhd` (Member 4). Keep a placeholder until its real replacement is compiled and connected to the top.
- `compile.do`, ModelSim project/library files, transcripts, and `.bak` files are build artifacts/support or backups, not Member 2 RTL modules.

## 8. Verification status and limits

- The Member 2 assembler's Python test suite recorded 27 passing tests in the prepared project copy.
- The RTL testbenches need to be compiled and run against the exact current files in `Test`; an earlier ModelSim failure showed that the Member 4 regression testbench still had old port-map names for `stack_control` and `interrupt_controller`.
- A top-level smoke test using placeholders verifies only the connected Member 2 path and those temporary interfaces. Full processor verification requires real Fetch, Execute, MEM, and hazard modules plus the project's end-to-end tests.

## 9. Detailed handling rules

### Instruction decode, instruction by instruction

All controls start from safe NOP-like defaults. If `Valid=0`, stale W1 opcode bits do not activate side effects. Reserved opcode values are flagged and otherwise keep safe defaults.

| Instruction group | Decode and operand handling |
| --- | --- |
| NOP / reserved | No write, memory, I/O, stack, or flag side effects. Reserved encodings assert the reserved indicator. |
| HLT | Marks a halt instruction; it does not immediately stop the whole pipeline. Final halt is handled later by the WB event. |
| SETC | Selects the SETC ALU operation and enables only Carry update. |
| IN | Enables I/O read, register write, and memory-data writeback selection. Destination is F1; it does not declare a GPR source. |
| OUT | Enables I/O write and marks the B-side register as used; the one-bit B mux selects F2. |
| NOT / INC | Read F1 through the A selector, write F1, select NOT/INC, and enable the corresponding flags (INC enables C/Z/N; NOT enables Z/N). |
| MOV | Reads F2 on B, passes B through the ALU, and writes F1. |
| SWAP | Phase 0 reads F1 and F2, sends the normal move micro-operation, and writes F1. Phase 1 requests no new RF operands, selects F2 as destination, and sends the saved temporary value through the PASS_A path. The execution temporary itself belongs to Member 3. |
| ADD / SUB / AND | Read A from F2 and B from F3, write F1, and select the matching ALU operation. ADD/SUB update Z/N/C; AND updates Z/N. |
| IADD | Reads F2 as A, takes B from W2, writes F1, and enables Z/N/C. |
| CMP | Reads F1 as A and F2 as B, selects SUB and enables Z/N/C, but disables GPR write. |
| SHR / SHL | Read F1 as A, take the shift amount from W2, write F1, set the shift control, and enable Z/N/C. |
| PUSH | Reads F2 as B, writes memory using the stack address, requests SP decrement, and marks a memory write. Actual memory acceptance/SP commit are handled by Member 4. |
| POP | Selects the stack address, requests SP increment and memory read, and writes loaded data to F1. Memory response/commit are handled by Member 4. |
| LDM | Selects W2 as ALU input B, passes it through, writes F1, and does not update flags. |
| LDD | Uses F2 as the base source, requests memory read and writes loaded data to F1. Effective-address calculation and data response belong to execution/MEM modules. |
| STD | Uses F2 as base on A and F3 as store data on B, and requests a memory write. The EX/MEM and MEM path perform the address/data transfer. |
| JZ / JN / JC | Set the respective branch type; condition evaluation and target resolution belong to Member 3. |
| JMP | Marks the unconditional branch control for the execution/branch path. |
| CALL | Marks unconditional control transfer, selects stack memory, stores sequential PC, and requests SP decrement/write. MEM acceptance is handled by Member 4. |
| RET | Selects stack memory, requests read and SP increment, and marks the return event for WB/recovery. |
| INT | Marks a software interrupt request but leaves pipeline memory/SP controls inactive; the interrupt controller owns frame/vector work. |
| RTI | Selects stack read and SP increment, marks both return/RTI state, and lets WB emit the coordinated return and CCR-restore events. |

### Register-field selection by instruction syntax

`F1`, `F2`, and `F3` are the fields in W1, not universal names for destination/source. The decoder tells the operand selector which actual fields to read:

| Assembly form | Destination | Read A | Read B |
| --- | --- | --- | --- |
| `ADD/SUB/AND Rd,Rs1,Rs2` | F1 (`Rd`) | F2 (`Rs1`) | F3 (`Rs2`) |
| `MOV Rd,Rs` | F1 (`Rd`) | unused | F2 (`Rs`) |
| `CMP Rs1,Rs2` | none | F1 (`Rs1`) | F2 (`Rs2`) |
| `NOT/INC R` | F1 (`R`) | F1 (`R`) | unused |
| `OUT R` / `PUSH R` | none | unused | F2 (`R`) |
| `LDD Rd,off(Rbase)` | F1 (`Rd`) | F2 (`Rbase`) | unused |
| `STD Rdata,off(Rbase)` | none | F2 (`Rbase`) | F3 (`Rdata`) |
| `IADD Rd,Rs,imm` | F1 (`Rd`) | F2 (`Rs`) | W2 |
| `SHL/SHR R,amount` | F1 (`R`) | F1 (`R`) | W2 |
| `SWAP Ra,Rb` | phase 0 F1, phase 1 F2 | phase 0 F1 | phase 0 F2; phase 1 unused |

### Issue, holds, flushes, and one-shot effects

- `micro_fire` means ID actually issues a micro-operation when IF/ID is valid, the HDU permits issue, reset is inactive, and no older recovery kills the instruction.
- Ordinary instructions are consumed when they fire. SWAP phase 0 fires but retains the IF/ID instruction; phase 1 fires and consumes it. A denied issue does not advance the phase.
- ID/EX1 register priority is reset, then flush, then load, then hold. Flush clears `Valid`; a hold preserves both payload and validity.
- MEM/WB register priority is reset, then flush, then replacement load, then hold/commit. A replacement clears the old `committed` state so it cannot suppress the new occupant's event.
- `WB_Commit = MEM_WB.Valid AND NOT committed AND NOT reset AND NOT kill_wb`. Register write is additionally gated by `RegWrite`. RET/RTI/HLT events are also one-shot commit-qualified events.
- WB forwarding validity is separate from one-shot commit: a held valid register-writing occupant can remain a forwarding source after its side effect has fired.
- RTI extracts the return address from `LD_Data[11:0]` and the four-bit flags from `LD_Data[15:12]`. The CCR-width/slice contract must stay aligned with the MEM frame format.

### Recovery and halt handling

- `recovery_select` checks requests in order: reset, WB return/RTI, MEM interrupt/vector, then EX2 branch. The first valid request supplies `rec_src` and `rec_target`; younger simultaneous requests are indicated as suppressed.
- This selector does not calculate a branch target, write the PC, or perform stage flushes. Those actions remain at their owning Fetch/HDU/side-effect interfaces.
- A live HLT in ID raises early stop to prevent new Fetch/refill. If an older recovery kills it, early halt is canceled. Older pipeline work can continue draining.
- Only the one-shot committed WB HLT sets `final_halted`; final halt remains set until reset. The early stop signal is not a global pipeline-advance signal.

### Assembler source forms and binary fields

| Source form | W1/W2 construction |
| --- | --- |
| No-operand ops (`NOP`, `HLT`, `SETC`, `RET`, `RTI`) | Opcode with remaining fields zero; one word. |
| F1-register ops (`IN`, `NOT`, `INC`, `POP`) | Register in F1; one word. |
| F2-register ops (`OUT`, `PUSH`) | Register in F2; one word. |
| Two-register (`MOV`, `SWAP`, `CMP`) | First register in F1, second in F2; one word. |
| Three-register (`ADD`, `SUB`, `AND`) | Registers in F1/F2/F3; one word. |
| `IADD Rd,Rs,imm` | F1=Rd, F2=Rs, W2=immediate; two words. |
| `SHL/SHR R,amount` | F1=R, W2=amount; two words. |
| `LDM Rd,value` | F1=Rd, W2=value; two words. |
| `LDD Rd,off(Rbase)` | F1=Rd, F2=base, W2=offset; two words. |
| `STD Rdata,off(Rbase)` | F1=0, F2=base, F3=data, W2=offset; two words. |
| `JZ/JN/JC/JMP/CALL target` | Target is absolute word address in W2; two words. |
| `INT index` | Index 0/1 in W1 bit 0; one word. |

The assembler's first pass assigns addresses and labels using each instruction's word length. The second pass validates operands and emits words. It rejects duplicate/undefined labels, invalid registers and operand counts, out-of-range values, code/vector/stack collisions, and branch targets that do not identify a code instruction start. `.WORD` can populate vector/data words; the default code start is address 4 and the default reserved stack region is the top 16 words. `--wide` relaxes the normal immediate range to 32-bit values.