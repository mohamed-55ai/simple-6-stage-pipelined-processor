# Member 3 Coding Plan: Execute, Flags, Forwarding, and Prediction

**Project:** Simple six-stage pipelined processor (V8 plan)  
**Owner:** Member 3  
**Status:** Execution in progress; see implementation notes below  
**Language/clock:** VHDL-93, one rising-edge clock, 50 MHz target (20 ns)

This plan turns the Member 3 handoff into an implementation sequence with explicit logic, interfaces, ownership, and exit criteria. The shared contract and agreed package/interface decisions take precedence over proposed names or encodings in this plan. Implementation has started in `src/` and `verification/`; shared package integration and the architecture-specific tests remain outstanding.

## 1. Scope and ownership

Member 3 owns the execution datapath and branch prediction/resolution:

- ALU operation decoding, 32-bit ALU, raw flags, and shift carry behavior.
- Newest-producer forwarding and operand readiness reporting.
- SWAP Temp value capture/use and EX1 datapath.
- EX2 effective-address calculation, branch outcome/correction, and CCR updates.
- EX1/EX2 and EX2/MEM execution pipeline registers, using Member 2's shared record types.
- Required static predictor; optional dynamic predictor only after static correctness.
- Sequential Python reference model and the tests listed in the Member 3 handoff.

Member 3 does **not** own the global PC, global oldest-recovery selector, Decode SWAP issue/phase controller, pipeline-wide advance/flush generation, or late-memory completion. Those are respectively coordinated with Members 1, 2, and 4. Member 3 emits qualified execution outcomes/proposals and must not add a competing PC writer.

### Execution snapshot

The M3 implementation is merged under `RTL/execution/`, `RTL/predict/`, and `RTL/pipeline/`, with the Python model and benches under `verification/` and `tb/`. The EX1/EX2 and EX2/MEM registers now use typed shared records. `input_data` is carried through those boundaries for Member 4 Option B, and EX1/EX2 retains full 32-bit W2. Unconditional branch identity is derived from `Pred_Valid` and `Branch_Type`. V41's frame example is consistent when address 200 is read as decimal. These edits have not yet been compiled or jointly verified; a Member 1/top-level source is still absent. See [the merged integration plan](INTEGRATION_MERGE_PLAN.md).

## 2. Contract to freeze before coding

Confirm these with the named owners and record any change in the shared contract before dependent modules are wired:

| Contract item | Working rule | Confirm with |
|---|---|---|
| Types and records | Import `work.isa_pkg`; use `word_t`=32, `addr_t`=12, `reg_id_t`=3, CCR=4. Do not duplicate declarations. | M2 |
| Event qualification | `EX2_Fire` means a valid EX2 instruction advances/resolves once and is not killed by an older event. `EX1_Fire` similarly qualifies Temp capture. | M2 + M4 |
| Branch identity | **Frozen by `isa_pkg`:** `Branch_Type` is 00 none, 01 JZ, 10 JN, 11 JC; `Pred_Valid=1` identifies JZ/JN/JC/JMP/CALL. Derive unconditional as `Pred_Valid AND Branch_Type=BR_NONE`; no extra record bit. | M2 package |
| Recovery interface | EX2 outputs a live correction proposal and correct next PC. M2 selects the oldest recovery; Member 3 never directly writes Fetch PC. | M2 |
| Prediction interface | Combinational lookup for a complete candidate. `Pred_Valid/Taken/PC` belong to that candidate; M1 associates them with the accepted packet and redirects only on `packet_fire`. | M1 |
| IRQ observation | Expose `branch_resolved` and the 12-bit correct/actual next PC on every surviving resolved control-flow instruction, including correct predictions, for M4 resume tracking. | M4 + top |
| Register widths | Shared records now carry M4's 32-bit Option B input payload through EX1/EX2 and EX2/MEM. W2 remains full width through EX1, then its low 12 bits are carried across EX1/EX2 for target/address use; current record widths are 187 and 141 bits respectively. The total declared pipeline payload is 678 bits. | M2 + M4 |
| ALU and source encodings | One shared package mapping for ALU operations and operand selectors; use the control table proposal only after M2 freezes it. | M2 |
| Reference-model API | Agree on image format, step/run API, and how sampled IN/IRQ boundaries are supplied. | M4 + assembler owner |

## 3. Planned file layout

These paths follow the Member 3 handoff and may be renamed once with the team. Keep the ownership boundaries even if the repository chooses a flatter layout.

| Planned file | Responsibility |
|---|---|
| `RTL/execution/alu_control.vhd` | Translate package ALU op encodings into safe ALU modes. |
| `RTL/execution/alu.vhd` | Combinational arithmetic, logic, shifts, result and raw flags. |
| `RTL/execution/forwarding_unit.vhd` | Producer match priority, readiness, and A/B selection. |
| `RTL/execution/swap_temp.vhd` | Capture original forwarded A on live SWAP phase 0 and expose phase 1 Temp. |
| `RTL/execution/ex1_stage.vhd` | Operand muxing, ALU, forwarded Base/ST_Data extraction, EX1 result payload. |
| `RTL/execution/effective_address.vhd` | 12-bit word-address addition for LDD/STD. |
| `RTL/execution/ccr.vhd` | Masked Z/N/C writes, taken-branch flag clear, RTI restore priority. |
| `RTL/execution/branch_resolution.vhd` | Actual branch outcome, correct next PC, mismatch proposal. |
| `RTL/execution/ex2_stage.vhd` | EX2 result/side-effect qualification and output payload assembly. |
| `RTL/predict/static_predictor.vhd` | Required baseline policy for complete instruction candidates. |
| `RTL/predict/dynamic_predictor.vhd` | Optional BHT, behind a static-disable generic. |
| `src/pipeline/ex1_ex2_register.vhd` | Capture/hold/flush EX1 output using shared record. |
| `src/pipeline/ex2_mem_register.vhd` | Capture/hold/flush EX2 output using shared record. |
| `verification/reference_model.py` | Independent sequential ISA behavior and public step/run API. |
| `tb/tb_alu_forward.vhd` | ALU, forwarding, Base/ST_Data and SWAP Temp tests. |
| `tb/tb_ex2_branch.vhd` | EA, CCR, branch resolution and recovery age tests. |
| `tb/tb_predictor.vhd` | Candidate timing, static policy, optional BHT/update tests. |
| `verification/tests/test_reference_model.py` | Golden encodings and architectural reference behavior. |

## 4. Datapath drawing review

Reviewed `DataPath3.drawio.xml` (pages include the main datapath and a separate “Dynamic Branch Predictor FSM”). The drawing is useful for tracing component connectivity, but it is not itself the final authority for signal widths or event semantics; use the shared V8 contract and package decisions where they differ. The plan below incorporates the datapath's real paths and calls out items to reconcile before implementation.

### Paths that the plan must implement

| Drawing path | Coding implication |
|---|---|
| Register-file operands → Forward Unit → `Base_Fwd_A` / `Base_Fwd_B` → Temp/ALU inputs | Keep forwarding ahead of all EX1 consumers. Treat the two forwarded values as independent sources; take address base from A and store/output data from B before the ALU source mux. The drawing's `Base_Fwd_B` label appears to serve forwarded B/store data; confirm the final port name with the team. |
| ALU Control → ALU, with `ALU Src2` selecting forwarded B or `Immediate` | Implement the operation decoder and the separate second-operand mux. Immediate selection affects ALU B only, not `Base_Fwd_B`/store data. |
| ALU result → EX1/EX2 → forwarding and downstream EX2/MEM result paths | Carry result and destination/write controls through the register so younger EX1 instructions can forward it. Readiness must override a nominal match when the producer is a pending load/IN. |
| Forwarded base + W2 → 12-bit ADD → `LD/ST_Addr` → EX2/MEM | Use the forwarded base and low 12-bit signed/two's-complement offset with modulo-4096 word addressing. Keep this separate from ALU result and store data. |
| EX1/EX2 branch/prediction metadata + current flags → Branch Resolution → Actual_Taken / Corrected Next PC / Redirect | Carry instruction PC, Seq_PC, Pred_PC, Pred_Taken and Pred_Valid with the instruction. Branch decision reads the current architectural flags; correction proposal is qualified by the EX2 live event and age control. |
| Branch resolution → `CLR_Z`, `CLR_N`, `CLR_C` → Flag register | The drawing models taken conditional-branch clearing as per-flag clear controls. Implement this as explicit per-bit next-state logic: decide from the pre-clear CCR, then clear only the tested flag on a surviving EX2 fire. |
| WB RTI frame data → flag restore mux → Flag register | Preserve RTI restore as higher priority than younger EX2 flag effects. Decode the saved flag bits from the agreed frame layout and force reserved CCR bit 3 to zero. |
| SWAP phase → operand/Temp muxes; forwarded A captured in Temp_Reg | Temp capture must use the forwarded original A on phase-0 EX1 fire. Phase 1 uses Temp for the first/pass operand. Add explicit Temp ownership/valid handling around stalls, reset, and flush, even though the drawing shows a simple register. |
| Static prediction and dynamic predictor paths; separate dynamic FSM page | Keep static lookup as the always-available baseline; make dynamic selection optional and ensure training is one-shot, conditional-only, and associated with the resolved instruction PC. Verify the FSM's exact transition labels against the component plan before coding; don't infer the counter convention solely from the drawn state glyphs. |

### Drawing/contract differences to resolve

1. **Flag width:** the drawing labels the current flag and Flag register as 3 bits, while the V8 shared contract uses a 4-bit `ccr_t` with bit 3 reserved/zero. Keep the package's 4-bit architectural representation, operate on Z/N/C as the low three bits, and confirm the mapping of frame bits to those flags with M2. Do not silently change the package to match the old drawing width.
2. **PC/next-PC width:** the drawing shows a 32-bit PC and “Corrected Next PC (32-bit)”; the V8 datapath contract uses 12-bit word addresses with architectural PC high bits zero. Prefer `addr_t` 12-bit execution/branch buses and zero-extend at any 32-bit architectural boundary. If the team keeps 32-bit buses in the drawing-derived top, explicitly constrain/normalize high bits and compare only the canonical 12-bit address.
3. **Redirect versus recovery:** the drawing has `Redirect`, `PC_redirect`, and several stage flush labels. The coding plan's EX2 output is a **proposal** to M2's oldest-recovery selector, not a direct PC/flush driver. Wire the proposal into the shared selector so an older RET/RTI wins and a resolving branch is not flushed with younger work.
4. **Shared Advance:** the drawing labels a shared Advance for multiple pipeline registers. The V8 contract distinguishes stage fire, MEM hold, and response capture while held. Do not blindly use one `Advance` for all Member 3 records or for Temp/CCR effects; get register load/consume enables and one-shot fire semantics from M2/M4.
5. **SWAP state ownership:** the drawing includes a Swap_Phase FF near Decode/Control Unit. That phase/issue state belongs to M2; Member 3 implements only Temp capture/use and execution behavior. Coordinate the phase transition edge so phase 0 capture is visible to phase 1 after the rising edge.
6. **Prediction identity:** the datapath shows Pred_Valid, Pred_Taken and Pred_PC but no obvious independent unconditional bit in the visible pipeline metadata. The no-extra-bit implementation is safe only if the agreed invariant that Pred_Valid identifies JZ/JN/JC/JMP/CALL is preserved in static and dynamic modes. Otherwise add `Is_Uncond` to both ID/EX1 and EX1/EX2 records.

The drawing contains misspellings/legacy labels (for example “Fliush”) and illustrates control wires without defining their sampling edge or one-shot behavior. Retain intended connectivity but normalize names and behavior to the contracts above. The drawing contains memory, Hazard Control, INT and output blocks outside Member 3's ownership; their presence does not transfer ownership of those controllers to Member 3.

## 5. Detailed logic by component

### 5.1 ALU control and ALU

The ALU is combinational. It receives A and selected B as 32-bit words and a package-defined operation. Give every output a safe default before the operation case; unused encodings become NOP, never inferred latches. Keep raw flags separate from architectural CCR writes.

| Operation | Result | Carry behavior |
|---|---|---|
| NOP | 0 or documented pass-through with all write masks disabled | No architectural effect |
| PASS_A / PASS_B | Selected operand | No flag write unless a separate control mask requests it |
| NOT_A / AND | Bitwise result | Preserve C |
| INC_A / ADD / IADD | 32-bit wrapped sum | C is carry-out from a 33-bit unsigned sum |
| SUB / CMP | 32-bit wrapped difference | C is unsigned borrow (`A < B`) per team contract |
| SETC | Pass-through or defined neutral result | Raw C=1; only C mask enabled |
| SHL / SHR | Logical shift | See full-width count rules below |

For all result-producing operations, `Z = 1` exactly when result is zero and `N = result(31)`. The control mask decides which flags can update. CMP uses subtraction flags but `RegWrite=0`.

Shift count must be classified from all 32 bits before conversion or shifting:

1. `n=0`: result A; recompute Z/N; suppress C write so old C is preserved.
2. `1<=n<=31`: logical result; C is the last bit shifted out.
3. `n=32`: result zero; SHL C=A(0), SHR C=A(31).
4. `n>32`: result zero and C=0.

Do not mask the count to five bits. EX1 forms `En_C_eff = En_C AND (NOT Is_Shift OR W2 /= 0)`. The shift unit must not itself update CCR.

### 5.2 Forwarding and operand selection

Resolve A and B independently using each operand's actual source ID and `Use_A/Use_B` bit. Search in age order (youngest first):

1. EX1/EX2
2. EX2/MEM
3. MEM/WB, forwarding final `WB_Data`
4. Register-file value captured in ID/EX1

A producer matches only when valid, writes a register, and has matching `Rd`. If the **youngest matching** producer is not ready (for example a load or IN whose final data is pending), report a dependency/stall. Never skip it to use an older matching value. R0 is an ordinary writable register and participates in matching.

After choosing `FwdA/FwdB`, derive independent values before the ALU B mux:

- `Base = FwdA(11 downto 0)` for address generation.
- `ST_Data = FwdB` for STD/PUSH/OUT and any store-data path.
- `ALU_B = W2` when the decoded second source is immediate; otherwise `FwdB`.

This separation is essential: selecting W2 for ALU B must not replace the forwarded store data. `Use_A/B=0` suppresses false dependencies. Return both selected data and readiness/forward source so HDU integration can stall on late producers.

### 5.3 SWAP Temp and EX1

SWAP is issued as two Decode micro-operations but remains architecturally atomic. Phase 0 reads both original operands: it writes original B to destination 1 and captures original forwarded A in Temp. Phase 1 writes Temp (the original A) to destination 2. Neither phase updates CCR.

- `Temp_EN` only when a valid, live phase-0 instruction fires in EX1 and is not killed by an older recovery.
- No Temp update on hold, invalid bubble, phase 1, reset, or killed phase 0.
- Phase 1 selects Temp for the A/pass path and must have valid Temp ownership belonging to this SWAP.
- A stall between phases preserves Temp. A flush/reset cancels ownership so later unrelated SWAP work cannot consume stale data.
- Capture phase 0's forwarded A, not stale register-file data.

EX1 should be a thin combinational datapath around forwarding, SWAP selection, ALU control/ALU, and result packing. It does not commit flags. It forwards unchanged metadata/controls needed by EX2 and records Base, ST_Data, full raw ALU result/flags, and the branch/prediction metadata. Only truncate W2 to 12 bits when creating the EX1/EX2 address-offset field; immediate and shift logic use full W2.

### 5.4 EX1/EX2 and EX2/MEM registers

Use Member 2's package records and named fields. Do not make a private record copy. Implement synchronous reset and explicit priority:

1. Reset or directed flush clears `Valid` (flush wins over hold).
2. On register load, capture the complete next payload and its incoming `Valid`.
3. On consume without replacement, clear `Valid`.
4. Otherwise hold payload and `Valid` stable.

Do not assume one global advance equation fits every register; use the stage-specific load/consume permissions from the integration contract. Keep payload stable across holds, and ensure the resolving branch itself can advance to EX2/MEM while younger work is flushed. Retain enough valid producer data during a downstream hold for older/younger forwarding as agreed with M4. Prevent repeated architectural effects with one-shot fire/completion events rather than clearing data needed for forwarding.

### 5.5 Effective address and EX2

For LDD/STD, calculate `EA = (Base[11:0] + W2[11:0]) mod 4096`. This is a word address; do not shift it. The calculation does not write flags and is independent from ST_Data. Stack, vector, and interrupt addresses are selected by their owning MEM/controller logic, not this adder.

Resolve branch control from the pre-update CCR. For JZ/JN/JC, read only the selected Z/N/C bit; for JMP/CALL, unconditional status makes the target taken. `Correct_Next_PC = Target` if taken, otherwise `Seq_PC`. `Seq_PC` is the fall-through address of this instruction, not Fetch's current request PC. Compare the correct next address against the path recorded as followed (`Pred_PC` when valid, otherwise `Seq_PC`) and emit a correction only on mismatch.

Qualify branch resolution, correction, predictor training, and branch flag clearing with a live `EX2_Fire` and no older kill. On a correct prediction there is no redirect, but the surviving branch still resolves and trains/clears as specified. A branch correction flushes younger work while the branch itself advances; a winning older RET/RTI suppresses the younger branch's flags, training, and proposal. A CALL's `Seq_PC` remains available to MEM as its return address even when its predicted path redirects early.

### 5.6 CCR

Store CCR as four bits with `CCR(3)=0`. Reset to zero under the shared reset convention. Next-state priority:

1. Reset.
2. One-shot older RTI restore at WB commit, restoring the saved architectural flags (top four frame bits) and forcing bit 3 to zero.
3. Surviving EX2 operation on `EX2_Fire`.
4. Hold.

For ALU operations, independently update Z/N/C only where their enables are asserted. A taken JZ/JN/JC clears only the tested bit after using its old value to decide the branch; this clear happens even when prediction was correct. Untaken branches preserve flags. A branch held in EX2 must not clear repeatedly. RTI's older restore wins over and kills younger flag effects.

### 5.7 Static and optional dynamic prediction

Static prediction is the required first implementation and has no table state:

| Complete candidate | Pred_Valid | Pred_Taken | Pred_PC |
|---|---:|---:|---|
| JZ/JN/JC | 1 | 0 | Seq_PC |
| JMP/CALL | 1 | 1 | W2(11:0) |
| All others, including RET/RTI/INT | 0 | 0 | Seq_PC |

For incomplete candidates, drive both flags low and a defined address (Seq_PC when available). Compute candidate metadata independent of readiness and packet acceptance. M1 must associate it with the candidate and use it only on accepted packet admission. Never redirect on a partial long instruction, a stalled unaccepted packet, or repeatedly from a held packet. Preserve the accepted branch packet while discarding younger sequential fetch work.

Dynamic prediction is bonus work after the static regression is stable. Keep the public packet format unchanged and provide a generic that disables/removes table state for the ranking build. The current proposal is a 16-entry, 2-bit saturating counter table indexed by PC(3:0), initialized weakly not-taken (`01`), with MSB as direction. Freeze size/reset/read-old behavior with the team before coding. Train only surviving conditional branches on one-shot EX2 fire, using the resolved branch's instruction PC, not the live Fetch PC. Aliasing may affect prediction quality, never architectural results.

### 5.8 Sequential reference model

Implement an ISA-level model independent of RTL control-unit wiring. State includes PC, SP, R0–R7, CCR, OUT, and word-addressed RAM/image. Provide a documented `step()` and `run()` API with deterministic stop/fault behavior. Model architectural SWAP atomically; apply branch next-PC, CALL return address A+2, INT return address A+1, packed frames, RTI restore, stack updates, memory, and I/O according to the shared contract. The harness supplies recorded IN samples and IRQ acceptance boundaries from M4. Keep instruction decoding and arithmetic separate from RTL signal encodings so the model can serve as an independent oracle.

## 6. Implementation sequence and gates

| Gate | Work | Exit evidence |
|---|---|---|
| 0. Interface freeze | Read package, control table, source-use rules and fire/kill contract; resolve open items in Section 2. | Agreed ports, record fields/widths, branch identity and reference API. |
| 1. Arithmetic foundation | Implement ALU control, ALU and EA; write arithmetic/reference helpers. | Golden add, borrow, immediate, logical, shift-boundary and modulo-address cases. |
| 2. Forwarding | Implement producer matching, priority, readiness, A/B muxing, Base and ST_Data. | ALU chains, R0, same-destination old ALU/new pending load, store data and base tests. |
| 3. SWAP and EX1 | Implement Temp ownership/capture, phase selection and EX1 output construction. | Both destinations correct; no Temp overwrite on stall/flush/IRQ; forwarded original captured. |
| 4. Pipeline records | Implement EX1/EX2 and EX2/MEM records against package types. | Hold stability, flush-over-hold, reset/load priority, consume/refill, branch-preserved-on-redirect. |
| 5. EX2 effects | Implement EA, branch decision/correction, CCR masks and RTI priority. | CMP→JC; repeated JZ; held EX2 one-shot; older RET/RTI cancels younger effects; CALL survives own correction. |
| 6. Static integration | Connect static metadata to Fetch candidate and EX2 recovery contracts. | W2 timing, candidate PC identity, accepted-only prediction, static-only architectural programs. |
| 7. Reference comparison | Complete sequential semantics and joint input/IRQ interface; compare integrated runs. | Golden program results agree for registers, PC, SP, CCR, OUT, RAM and side-effect counts. |
| 8. Optional dynamic | Add BHT generic and exact update qualification; run same suite in both builds. | All saturation transitions, no wrong-path/repeated update, identical architectural final state. |

Do not start a dependent gate while its relevant interface is unresolved. Static correctness takes priority over the optional predictor.

## 7. Verification checklist

### ALU and addressing

- `FFFFFFFF + 1 -> 00000000`, Z=1, N=0, C=1.
- CMP 3,5 -> result `FFFFFFFE`, N=1, Z=0, borrow C=1, no GPR write.
- IADD 10,-5 -> 5, carry per full-width add rule.
- AND/NOT preserve C; SETC preserves Z/N.
- Shift counts 0, 1, 31, 32, 33, `FFFFFFFF`; especially SHL(1,32) and SHR(`80000000`,32) -> zero/C=1.
- EA `002 + (-4) -> FFE`; `FFF+1 -> 000`; no word-to-byte scaling and no CCR side effect.

### Forwarding, SWAP, records

- Newest ready producer wins; newest unready producer blocks older matches.
- Check both operands, same-Rd matches, R0, forwarded Base and forwarded store/OUT data.
- Ensure immediate B selection does not corrupt ST_Data.
- SWAP 10/20 produces swapped values and unchanged flags; test inter-phase hold, flush, IRQ boundary and new SWAP after cancellation.
- Each record holds stable, flush overrides hold, reset wins over load, and valid bubbles cannot cause effects.

### Branch, CCR, prediction

- Conditional branches use pre-clear flags; taken clears exactly one tested flag.
- Correctly predicted taken branch still clears/trains; untaken branch preserves flags.
- Held EX2 branch resolves/trains/clears once; older RET/RTI wins age priority.
- JMP works with dynamic predictor disabled; CALL target prediction does not kill the CALL's stack/return path.
- Static lookup waits for complete W2; packet stall causes no redirect; accepted packet redirects at most once.
- Resolved branch event reports actual next PC even on correct taken prediction when IRQ drain uses it.

### Reference and full programs

- Compare architectural R0–R7, PC, SP, CCR, OUT and RAM at stop.
- Count memory writes, stack updates, OUT writes, flag updates and branch resolutions to catch duplicate side effects hidden by equal final data.
- Include the handoff cases V12–V26, V33–V38, V43–V44 and V50–V51, plus relevant joint cases V11, V25, V37–V40, V48. Coordinate shared harness ownership rather than duplicating Member 4's interrupt tests.

## 8. Coding and review conventions

- VHDL-93 only: `numeric_std`, explicit conversions, complete sensitivity lists, no `process(all)`, no reading `out` ports internally, one driver per signal.
- Use `std_logic`/`std_logic_vector` at module boundaries as the package defines; use unsigned arithmetic internally and explicit widths.
- Default every combinational output and control each path. Keep raw calculation separate from state-update qualification.
- Name fire, valid, ready, kill and completion events distinctly. A valid stage is not automatically ready or committed.
- Add comments for non-obvious age/priority rules, not line-by-line narration.
- Keep waveform stimuli and expected values in the testbench; avoid testbench forcing that bypasses the producer/readiness or recovery logic under test.
- Review neighboring interface behavior with M1/M2/M4 as each gate lands.

## 9. Definition of done

Member 3's required work is ready for integration when all required modules compile in VHDL-93 against the shared package; component and joint acceptance cases pass; reference-model comparisons match architectural state and side-effect counts; held/killed instructions produce no repeated or wrong-path effects; and the public interfaces and evidence are documented. Dynamic prediction is separately optional and must not be treated as complete until static and dynamic builds agree architecturally.

## Source documents

- `00_SHARED_CONTRACT.md`
- `02_MEMBER_3_INTERFACE.md`
- `MEMBER_3_EXECUTION_PREDICTION.md`
- `implementation-plan/00_README.md`
- `implementation-plan/01_LOGIC_REVIEW.md`
- `implementation-plan/02_ARCHITECTURE_CONTRACT.md`
- `implementation-plan/03_IMPLEMENTATION_ROADMAP.md`
- `implementation-plan/04_VERIFICATION_PLAN.md`
- `implementation-plan/05_COMPONENT_COVERAGE.md`
- `implementation-plan/support/CONTROL_TABLE.md`
- `implementation-plan/support/ISA_TYPES_PACKAGE.md`
- Stage plans: `stages/03_EX1.md`, `stages/04_EX2.md`
- Component plans: ALU, ALU_CONTROL, FORWARDING_UNIT, SWAP_TEMP_REGISTER, EFFECTIVE_ADDRESS_ADDER, CCR, BRANCH_RESOLUTION, STATIC_PREDICTOR, DYNAMIC_PREDICTOR
- Register plans: `pipeline-registers/ID_EX1.md`, `EX1_EX2.md`, `EX2_MEM.md`
