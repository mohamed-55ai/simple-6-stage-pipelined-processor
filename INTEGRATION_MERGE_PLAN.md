> Historical plan for the partial merge at d25d527. See [current integration results](docs/INTEGRATION.md) for the combined design.

# Member 2 + Member 3 + Member 4 Integration and Merge Plan

**Purpose:** merge the available member deliverables against the V8 plan, identify remaining blockers, and define an ordered path to one compilable processor.  
**Review basis:** `md/member2.md`, `md/member4.md`, `MEMBER_3_CODING_PLAN.md`, `RTL/Common/isa_pkg.vhd`, current `RTL/`, `src/`, `tb/`, assembler, and the shared architecture/implementation plans.  
**Status:** partial RTL merge applied. Member 3 execution/predictor sources now live under `RTL/`; shared records, typed EX1/EX2 and EX2/MEM registers, branch identity handling, Member 4's Option B interfaces, and the reference-model operand selection were updated. Added `tb/tb_in_ex1_to_mem.vhd` and `sim/run_in_ex1_to_mem.do` to check the Option B input sample through both typed registers into the real MEM data selector. This new bench has not been compiled or run. Full integration still lacks Member 1 transport, the processor top, and production record-to-record stage wiring.

## 1. Review result

The three members' responsibilities are mostly compatible, but the current tree is **not ready for a full processor compile**. Member 2 has published the common package and Decode/WB/control RTL. Member 4 has published MEM, stack, interrupt and hazard RTL plus a module-level testbench. Member 3's modules are now under `RTL/`; the execution-stage entities remain scalar interfaces, with typed records at the pipeline boundaries. There is no processor top or Fetch/arbiter implementation. The added IN-path bench tests the sampler, both typed registers, and MEM selection without instantiating Member 1.

Two concrete Member 3 integration errors were found:

1. `verification/reference_model.py` reads OUT and PUSH values from F1 and STD data from F1. Member 2's decoder and assembler contract use **F2 for OUT/PUSH**, and **F2 as STD base with F3 as STD data**. The independent reference model will disagree with assembled programs until corrected.
2. Branch resolution previously required an explicit `is_uncond` input. It now derives unconditional identity from `pred_valid` and `branch_type=BR_NONE`, matching M2's package invariant. Top-level integration still needs to preserve `pred_valid` for every branch/JMP/CALL in all prediction modes.

## 2. Ownership and integration boundary

| Member | Current deliverables | Owns at integration | Must provide to adjacent members |
|---|---|---|---|
| **M2** | `RTL/Common/isa_pkg.vhd`; Decode, RF, SWAP issue controller, ID/EX1 and MEM/WB registers, WB, recovery selector, halt control, assembler | Shared records/encodings, ID issue and source IDs/use flags, WB commit/data, recovery winner selection, final halt | Stable package and port names; `id_ex1_t`; `wb_data`, WB forwarding-valid/commit events; reset/flush/load permissions and selected recovery. |
| **M3** | `RTL/execution/*`, `RTL/predict/*`, typed pipeline registers, Python model and M3 benches | EX1/EX2 datapath, forwarding decisions, Temp capture/use, CCR/branch computation, prediction, EX1/EX2 and EX2/MEM payload transforms | `ex1_ex2_t` and `ex2_mem_t` contents; EA, ST_Data, ALU result, flags; branch correction proposal and correct next PC; producer availability. |
| **M4** | `RTL/control/hazard_control.vhd`; `RTL/memory/*`; `tb/tb_member4_opt_b.vhd` | Stage holds/bubbles/flush permissions, late memory/IN completion, stack and I/O commits, INT/IRQ sequencing and response ownership | EX1/EX2/EX2/MEM ready/fire/kill controls; one-shot `mem_done`; load data; MEM recovery proposal; IRQ drain/W2 signals; resolved branch resume boundary. |
| **M1 / top integration** | No current RTL found in this tree | Fetch/IF-ID, PC, RAM, arbiter, response tracker, processor top | Candidate metadata and packet events; actual accepted request pulses and owner-tagged responses; central wiring and compile order. |

One-owner rule: M3 proposes branch correction; M2 selects the oldest recovery; M1/top applies the selected PC and Fetch work discard. M4 owns MEM transaction completion and cannot ask M3 to replay a completed transaction.

## 3. Concrete findings to resolve before integration

| Priority | Finding | Why it matters | Required resolution |
|---|---|---|---|
| **Resolved in this merge** | **M3 reference-model operand fields disagreed with M2.** Model used F1 for `OUT`, `PUSH`, and STD store data. M2 says OUT/PUSH source F2; STD base F2/data F3. | Architectural comparisons were inconsistent with assembled field assignments. | Model now uses F2 for OUT/PUSH and F3 for STD data. Verification was not run. |
| **Resolved in this merge** | **M3 branch port could not connect to M2 records.** Branch resolver used explicit `is_uncond`, absent from shared records. | JMP/CALL identity could be undriven. | Branch resolution now derives unconditional from `pred_valid AND branch_type=BR_NONE`; the agreed Pred_Valid invariant still needs joint integration verification. |
| **Resolved in this merge** | **Member 4 Option B IN payload was absent from shared records.** | IN's sampled value had no agreed pipeline storage. | Added `input_data` to EX1/EX2 and EX2/MEM. W2 remains 32 bits through EX1 and is reduced to the agreed 12-bit address/target field at the EX1/EX2 boundary. Resulting widths: EX1/EX2 187 bits (prior 155-bit record + 32-bit input payload), EX2/MEM 141 bits. Total listed payload is 678 bits. |
| **Resolved in this merge** | **Member 4 interface entities were missing.** | M4 MEM wrapper references `output_interface`; Option B needs `input_interface`. | Added both in `RTL/io/`. The top still needs to instantiate the IN sampler and carry the record payload. |
| **Blocker** | **No top-level processor, Fetch/IF-ID, RAM arbiter or response tracker source is present.** M2 summary refers to `processor.vhd` and M4 summary refers to an `outputs/` package, but neither is in the current workspace. | There is no place to connect member ports, reset/clock, stage fires, recovery arbitration, or the selected Option B input payload. | Obtain/add M1 transport and the actual top-level integration shell. Update handoff paths to the committed project layout. |
| **Resolved in this merge** | **RTL was split across `RTL/` and `src/`.** M2/M4 use `RTL/`; M3 has been moved to `RTL/execution/`, `RTL/predict/`, and `RTL/pipeline/`. | Old commands could omit M3 modules. | `RTL/` is now the canonical RTL root. Update any local project file/README compile paths accordingly. |
| **Partly resolved** | **Typed M3 boundary registers exist, but execution-stage record adapters are still absent.** The scalar `ex1_stage`/`ex2_stage` entities are not yet connected to full M2/M4 records in a production top. | The IN testbench uses a small test-only EX1/EX2 record transform; it does not prove full processor wiring. | Add the production record adapters when the processor top and M1 interfaces are available. Keep M2's existing typed ID/EX1 and MEM/WB registers. |
| **High** | **Predictor and branch signal names differ across handoffs and M3 RTL.** Handoff names `branch_redirect_valid/pc` and `actual_next_pc`; M3 RTL names them `redirect_valid/pc` and `correct_next_pc`. | A top-level named port map will not connect without explicit adaptation; IRQ resume tracking needs the resolved next address even on correct predictions. | Freeze package/top-level names once, preferably `branch_redirect_valid`, `branch_redirect_pc`, `branch_resolved`, `actual_next_pc`; use aliases at the component boundary if retaining current entity names. |
| **High** | **M4's IRQ priority must be combined with M2's selector.** M4 says selected order WB return > MEM interrupt > EX2 branch > IF prediction. M2's `recovery_select` selects Reset > WB > MEM > EX2; IF prediction is outside it. | Avoid two independent selectors/PC writers and ensure M4's saved resume frontier observes the central winner. | Route `int_recovery_valid/pc` into M2 selector; feed its selected `recovery_valid/pc` back to M4 resume tracking and to M1 PC/flush. IF prediction remains Fetch-local and youngest. |
| **Medium** | RTI is described as `LD_Data[15:12]` in M2 WB and `{0, RAM_data[14:12]}` in M4 frame path. | These are equivalent only because CCR bit 3 is unused and frame bit 15 is always zero. | Keep the 4-bit CCR; define one shared unpack helper or named mapping `{unused=0,C,N,Z}` and assert bit 3 zero. |
| **Medium** | M4's handoff describes duplicate Option A/Option B folders and successful logs under `outputs/`, but the workspace contains one `RTL/` implementation and no `outputs/` or `sim/run_member4.do` artifact. | The reported regression cannot be reproduced from the files currently in this repository. | Preserve only selected Option B in the canonical tree; add a checked-in compile/run script and regenerate logs from these exact files after missing dependencies are supplied. |
| **Medium** | `md/member2.md` reports an assembler suite and top smoke test, but the described `tb_top_smoke.vhd` and assembler unit-test files are not present in the current listing. | The reported checks do not yet form reproducible repository evidence. | Add the tests or revise the summary to identify the exact external source and command; do not count them as integration acceptance until reproducible here. |

## 4. Decisions already consistent

- Widths align: `word_t` 32, `addr_t` 12, `reg_id_t` 3, `ccr_t` 4; CCR bit 3 is reserved/zero and Z/N/C are bits 0/1/2.
- V41 frame example is correct: its address 200 is decimal (`0x0C8`), INT returns to `0x0C9`, and CCR `0101` packs to frame `0x000050C9`.
- M2's `Pred_Valid` identity invariant supports deriving unconditional JMP/CALL from `pred_valid='1'` with `branch_type=BR_NONE`; no extra pipeline bit is needed if preserved in every predictor mode.
- M2's one-bit B selector is consistent with its current decoder/assembler contract: F2 or F3. OUT/PUSH use F2; STD uses F3 for data. This supersedes the older proposed control-table variant that selected F1 for those paths.
- M2's ID/EX1 flush/load/hold behavior and M4's stage-specific advance/hold model can coexist. M3 must use the actual M4/M2 fire and register-load controls rather than assuming one global advance.
- M2's WB commit and M4's MEM completion are separate one-shot events at their owning stages; neither should be reduced to `Valid AND Advance` alone.

## 5. Ordered merge sequence

### Gate 0 — Freeze one contract and one source tree

1. Use `RTL/Common/isa_pkg.vhd` as the canonical definitions; it already contains the record types, ALU encodings, branch types, selector enums, and bubble constants.
2. Resolve the M4 Option B field extension and publish the updated record widths/bubbles. Do not merge a top while M3 and M4 disagree about where `input_data` lives.
3. Freeze names and semantics for `EX1_Fire`, `EX2_Fire`, `mem_done`, per-register `load/consume/flush`, `branch_redirect_*`, `actual_next_pc`, M4 `input_data`, and accepted RAM events.
4. Choose canonical source paths and remove stale/duplicate build entries. Keep the VHDL-93 project requirement from the shared contract.

**Gate passes when:** package, ports, widths, and owner for every side effect are written down and the compile manifest points to exactly one source per entity.

### Gate 1 — Finish peer-owned modules and isolated regressions

1. M2 supplies the package, Decode/RF/SWAP/ID-EX1, WB/MEM-WB, recovery and halt modules; keep existing M2 benches with those exact files.
2. M4 adds missing `input_interface` and `output_interface`, extends the Option B payload path, and supplies the exact reproducible `run_member4` script for the selected files. Keep only Option B in the integration manifest.
3. M3 corrects reference-model source fields, changes branch resolution to the package-derived unconditional rule, and adapts EX1/EX2 and EX2/MEM registers to shared records.
4. Each owner compiles/runs only its standalone tests against the canonical source tree and records tool command/version.

**Gate passes when:** standalone M2, M3, and M4 suites pass against the same package and there are no unresolved entity/port/record differences.

### Gate 2 — Assemble the compile order

Use one ModelSim VHDL-93 manifest in dependency order (exact file list adjusted for the final chosen paths):

1. `RTL/Common/isa_pkg.vhd`
2. M3 leaf combinational units: `alu_control`, `alu`, `effective_address`, `forwarding_unit`, `branch_resolution`, static predictor; optional dynamic predictor only in its enabled configuration.
3. M2 decode leaves: `opcode_decoder`, `operand_selectors`, `register_file`, `swap_controller`.
4. M3 state/datapath: `swap_temp`, `ex1_stage`, `ex2_stage`, typed `ex1_ex2_reg`, typed `ex2_mem_reg`.
5. M2/M4 registers and WB: `id_ex1_reg`, `mem_wb_reg`, `writeback`, `wb_stage`.
6. M4 MEM leaves/wrappers: data access, stack, frame/vector, input/output interfaces, interrupt controller, MEM stage.
7. M2/M4 control: halt control, recovery selector, hazard control.
8. M1 modules: Fetch/IF-ID, PC/bootstrap, RAM, arbiter, response tracker.
9. Integrated processor top, then testbenches.

Do not compile both Option A and Option B variants or any stale duplicate entities. The current workspace lacks stages 6 (two interface entities), 8, and a top-level shell; those must be supplied before the full manifest can pass.

### Gate 3 — Wire stage records and owner events

1. ID emits `id_ex1_t`; M3 EX1 consumes it and forwards selected producer values from EX1/EX2, EX2/MEM, and final MEM/WB `wb_data`.
2. M3 builds EX1/EX2 and EX2/MEM records, including the selected Option B `input_data` field. Preserve W2 as 32 bits through EX1; use `w2(11:0)` only for EA/target/address fields.
3. M4 MEM receives the EX2/MEM record and actual accepted request/response ownership. It returns load/IN data, `mem_done`, stalls, stack/I/O effects, and INT recovery request.
4. M2 WB receives MEM/WB, emits final `wb_data`, `wb_fwd_valid`, and one-shot commit/RET/RTI/HLT events. Feed final `wb_data` back to Decode bypass and M3 forwarding.
5. M2 recovery selector combines WB, M4 MEM/INT, and M3 EX2 requests. Feed the selected event to top-level PC/flush logic, M4's IRQ resume tracker, and younger-kill inputs. Do not let a branch flush itself or an older accepted Data response.
6. Connect IRQ drain to Fetch: stop new W1, allow an already-started W2, report complete Fetch drain, and update resume frontier on accepted packets and central recoveries.

**Gate passes when:** one event trace shows correct stage payload, owner, fire, accepted request/response, recovery winner, and one-shot side effect for the same instruction sequence.

### Gate 4 — Joint integration regressions

Run in this order, using the checked-in VHDL-93 scripts:

1. M2 Decode/RF/WB/recovery benches and M4 Option B MEM/IRQ bench.
2. M3 ALU/forwarding, EX2/CCR/branch, static predictor, and reference-model tests.
3. Joint source-field cases: OUT/PUSH F2, STD base F2/data F3, forwarded Base/ST_Data, load-use, IN dependencies, SWAP phases.
4. Joint recovery cases: CALL predicted target with its push preserved, older RET/RTI over younger EX2 branch, M4 INT over EX2 branch, wrong-path HLT/store/OUT suppression.
5. Shared-memory cases: denied/accepted write exactly once, accepted read response captured while held, Data response survives Fetch redirect, owner/address tags match.
6. IRQ cases: partial W2 allowance, correct predicted branch resume PC, branch-resolved signal even without correction, nested INT/RTI and CCR reserved-bit zero.
7. Full program comparisons against the independent reference model, including side-effect counts and final R0–R7/PC/SP/CCR/OUT/RAM.

Only after these pass should dynamic prediction be enabled for comparison. Static and dynamic builds must match architecturally.

### Gate 5 — Quartus and delivery

After the integrated static build passes simulation, compile the actual top with the agreed Cyclone V project/device/clock constraints, verify M10K RAM inference and programming output, and record timing/resource evidence. Add dynamic mode as a separate build only if its full regression is also passing.

## 6. Merge acceptance checklist

- [ ] One canonical source tree and one VHDL-93 compile manifest; no duplicate Option A/Option B entities.
- [ ] Option B input sampler and its 32-bit data are captured/carried with valid/hold/flush behavior through both required stage boundaries.
- [ ] Shared record widths and bubble constants include all agreed fields; record bit totals are recalculated and documented.
- [ ] M3 reference model uses M2's exact W1 field assignments for all instructions.
- [ ] EX2 derives JMP/CALL identity consistently with `isa_pkg` and `Pred_Valid`; branch output names/aliases are frozen.
- [ ] M4 output/input interfaces, M1 Fetch/arbiter/tracker, and processor top are present in the compile manifest.
- [ ] M2 WB, M3 CCR/branch, M4 MEM/INT, and M1 Fetch each have a single owner and one-shot event.
- [ ] Standalone and joint VHDL-93 regressions pass reproducibly with logs from the exact checked-in files.
- [ ] Full architectural results match the reference model; only then run static synthesis and optional dynamic comparison.

## 7. Files reviewed

- `md/member2.md`, `md/member4.md`
- `RTL/Common/isa_pkg.vhd`
- `RTL/decode/{opcode_decoder,operand_selectors,register_file,swap_controller,id_stage}.vhd`
- `RTL/control/{hazard_control,recovery_select,halt_control}.vhd`
- `RTL/pipeline/{id_ex1_reg,mem_wb_reg}.vhd`
- `RTL/memory/{mem_stage,data_access_control,frame_vector_path,interrupt_controller,stack_control}.vhd`
- `RTL/wb/{writeback,wb_stage}.vhd`
- `src/ex/`, `src/predict/`, `src/pipeline/`, `verification/reference_model.py`, current `tb/`, and `assembler/assembler.py`
- Shared V8 contract and implementation-plan support/control/stage documents.
