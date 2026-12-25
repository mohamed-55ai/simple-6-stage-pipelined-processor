# Member 4 RTL Design and Changelog

## 1. Architecture overview and Option B decisions

### Selected IN path

The selected implementation is **Option B: sample `IN` in EX1**. The external 32-bit `IN_PORT` value is sampled by `input_interface` while a valid `IN` instruction is in EX1. Its `input_data[31:0]` result is carried in the Option B pipeline payload through both the EX1/EX2 and EX2/MEM registers. At MEM, `mem_stage` selects `ex2_mem_input_data` as `ld_data` when `io_read='1'`; otherwise the load-data path uses `mem_load_data` from the data-access controller. The resulting `ld_data` is the MEM/WB load value.

`mem_stage` does **not** instantiate `input_interface`; the top-level/pipeline integration must place the sampler in EX1 and add/connect the 32-bit payload field in both pipeline registers. `hazard_control.g_in_forward_from_ex1_ex2` defaults to `false`, so the safe default stalls consumers until the IN result is available through the normal MEM/WB path. Set it to `true` only when the processor top actually forwards the matching EX1/EX2 `Input_Data` value.

### Architectural decisions and boundary assumptions

- RTL and the bench use VHDL-93, rising-edge state updates, synchronous active-high reset, 32-bit words, 12-bit physical word addresses, 3-bit register IDs, and 4-bit CCR values.
- Pipeline and side-effect controls (`valid`, `advance`, `older_kill`, request, accepted, and drain signals) are active high. A held valid stage is not itself a new issue or commit event.
- One physical shared-memory transaction is accepted per edge by the M1 arbiter. Data/INT request signals, accepted pulses, and returned read responses are separate concepts. A write completes at `Write_Accepted`; an accepted read produces an owned, address-tagged registered response one cycle later.
- `resp_owner` is currently a scalar `std_logic_vector(1 downto 0)` adapter because the shared `isa_types_pkg.vhd` / `mem_owner_t` package is not in this deliverable. Default codes are BOOT=`00`, FETCH=`01`, DATA=`10`, INT=`11`. The top-level adapter must map its enum to those codes or override `mem_stage`'s DATA/INT code generics.
- `SP` is 32 bits and resets to decimal 4095 (`0x00000FFF`). Only the low 12 bits address the 4096-word RAM. Push/call decrement after an accepted write; pop/ret/rti increment after a successful read completion.
- INT/IRQ frames are `{16'b0, CCR[3:0], return_PC[11:0]}`. RTI restores the 12-bit PC and `CCR[2:0]`; the returned CCR is `{1'b0, RAM_data[14:12]}`, forcing `CCR[3]='0'`.
- The selected recovery is age ordered: WB return > MEM INT recovery > EX2 branch recovery > IF prediction. IF prediction flushes Fetch only; older recoveries kill younger pipeline entries.

### Directory layout

```text
outputs/
├── INTEGRATION_AND_COMPARISON_REPORT.md
├── MEMBER4_RTL_DESIGN_AND_CHANGELOG.md
├── rtl/
│   ├── common/                         # shared MEM, stack, frame, I/O, IRQ logic
│   │   ├── data_access_control.vhd
│   │   ├── frame_vector_path.vhd
│   │   ├── interrupt_controller.vhd
│   │   ├── output_interface.vhd
│   │   └── stack_control.vhd
│   ├── option_b_in_in_ex1/             # selected Option B modules
│   │   ├── hazard_control.vhd
│   │   ├── input_interface.vhd
│   │   └── mem_stage.vhd
│   └── option_a_in_in_mem/             # comparison variant; exclude from Option B build
│       ├── hazard_control.vhd
│       ├── input_interface.vhd
│       └── mem_stage.vhd
├── tb/
│   └── tb_member4_opt_b.vhd            # self-checking bench and RAM model
└── sim/
    ├── run_member4.do                  # ModelSim VHDL-93 compile/run script
    ├── run_member4.log                 # successful ModelSim transcript
    ├── modelsim.ini                    # generated local library mapping
    └── work/                           # generated ModelSim library (rebuildable)
```

`rtl/common/` contains modules shared by either IN placement. `rtl/option_b_in_in_ex1/` contains Option B-specific IN and HDU/MEM wrapper modules. The two option folders define duplicate entity names; compile only the selected option folder. `tb/` contains the regression. `sim/` contains its runner and local ModelSim artifacts. The report and this document are integration/defense references, not RTL compile units.

## 2. Module-by-module RTL breakdown

### 2.1 `stack_control.vhd`

**Purpose and role.** Owns the architectural 32-bit stack pointer, selects ordinary pipeline versus interrupt-controller controls, generates the physical stack RAM address, and applies exactly-once committed increments/decrements.

| Signal | Direction | Width | Source / destination | Description |
|---|---:|---:|---|---|
| `clk` | in | 1 | processor clock | State updates on rising edge. |
| `reset` | in | 1 | reset controller | Synchronous active-high reset to 4095. |
| `int_stack_active` | in | 1 | `interrupt_controller` / `mem_stage` | Selects controller controls over pipeline controls. |
| `pipe_sp_we` | in | 1 | decoded EX2/MEM stack control | Enables ordinary SP update. |
| `pipe_sp_addr_sel` | in | 1 | EX2/MEM stack control | `0`: SP; `1`: SP+1 for RAM address. |
| `pipe_sp_update_sel` | in | 2 | EX2/MEM stack control | `01`: increment; `10`: decrement; otherwise hold. |
| `pipe_sp_commit` | in | 1 | `data_access_control` | Pulse only when ordinary stack transaction completed. |
| `int_sp_we` | in | 1 | interrupt controller | Enables controller SP update (frame write). |
| `int_sp_addr_sel` | in | 1 | interrupt controller | Selects SP or SP+1 for controller RAM address. |
| `int_sp_update_sel` | in | 2 | interrupt controller | Controller update code; frame push uses `10`. |
| `int_sp_commit` | in | 1 | interrupt controller | Pulse on accepted controller frame write. |
| `sp_value` | out | 32 | top-level / WB / debug | Current full architectural SP. |
| `sp_mem_addr` | out | 12 | frame/address mux | Low-12-bit SP or low-12-bit SP+1 address. |

**Internal state and corner cases.** `sp_reg` is an unsigned 32-bit register. `selected_sp_we`, `selected_addr_sel`, `selected_update`, and `selected_commit` form the owner mux. The interrupt owner wins only while `int_stack_active='1'`; otherwise the pipe controls are selected. An update requires both selected WE and selected commit. Thus a denied write/read cannot update SP, and repeated held completion is prevented by the completion source. Address arithmetic is explicitly 12-bit; SP update arithmetic is 32-bit.

### 2.2 `output_interface.vhd`

**Purpose and role.** Implements the architectural 32-bit OUT port as a MEM side effect from store data.

| Signal | Direction | Width | Source / destination | Description |
|---|---:|---:|---|---|
| `clk` | in | 1 | processor clock | Rising-edge update. |
| `reset` | in | 1 | reset controller | Synchronous active-high reset; clears output. |
| `mem_valid` | in | 1 | EX2/MEM valid | Qualifies a live MEM instruction. |
| `io_write` | in | 1 | decoder / EX2/MEM | Identifies OUT. |
| `older_kill` | in | 1 | selected recovery | Suppresses a wrong-path OUT before its commit edge. |
| `mem_advance` | in | 1 | hazard control | Indicates MEM may advance/retire. |
| `st_data` | in | 32 | EX2/MEM store-data path | Value written to OUT. |
| `out_port` | out | 32 | top-level output pins / processor | Registered OUT value. |

**Internal state and corner cases.** `out_reg` stores the port value; `out_done` records a held OUT already performed. When the instruction is valid, `io_write='1'`, not killed, and `out_done='0'`, the next edge writes `st_data`. If MEM is held (`mem_advance='0'`), `out_done` prevents a changed `st_data` from causing a second write. Invalid, non-OUT, killed, or reset conditions clear/reinitialize the done state. An older kill must arrive before the side-effect edge; an already committed architectural I/O write cannot be undone.

### 2.3 `data_access_control.vhd`

**Purpose and role.** Owns ordinary MEM read/write request persistence, response matching, MEM stall/completion, stable load data, and the ordinary pipeline stack-commit pulse. It consumes a DATA-owner-qualified response from `mem_stage`.

| Signal | Direction | Width | Source / destination | Description |
|---|---:|---:|---|---|
| `clk` | in | 1 | processor clock | Rising-edge state updates and response capture. |
| `reset` | in | 1 | reset controller | Synchronous active-high clear; suppresses requests. |
| `mem_valid` | in | 1 | EX2/MEM | Live MEM instruction. |
| `mem_advance` | in | 1 | hazard control | Retires a completed MEM instruction. |
| `older_kill` | in | 1 | recovery selector | Cancels younger Data requests/effects. |
| `int_active` | in | 1 | interrupt controller | Blocks ordinary Data requests during controller ownership. |
| `is_mem_read` | in | 1 | EX2/MEM controls | Load/pop/return/RTI memory read classification. |
| `is_mem_write` | in | 1 | EX2/MEM controls | Store/push/call memory write classification. |
| `data_addr` | in | 12 | frame/address mux | Selected physical word address. |
| `data_wdata` | in | 32 | frame/vector/write-data mux | Selected ordinary write payload. |
| `sp_we` | in | 1 | EX2/MEM controls | Requests stack update on completed stack operation. |
| `data_read_accepted` | in | 1 | M1 arbiter | Actual accepted ordinary read edge. |
| `write_accepted` | in | 1 | M1 arbiter | Actual accepted ordinary write edge. |
| `data_resp_valid` | in | 1 | response tracker via `mem_stage` | DATA-owner-qualified one-cycle response-valid. |
| `data_resp_addr` | in | 12 | response tracker | Address tag captured with that accepted read. |
| `data_resp_data` | in | 32 | synchronous RAM / tracker | Registered data corresponding to `data_resp_addr`. |
| `data_read_req` | out | 1 | M1 arbiter Data-read input | Held until actual acceptance; one request per transaction. |
| `data_write_req` | out | 1 | M1 arbiter Data-write input | Active until accepted; deasserts after write completion. |
| `mem_data_stall` | out | 1 | hazard control / MEM wrapper | High until matching read response or accepted write. |
| `mem_load_data` | out | 32 | MEM load mux / WB | Captured/matching load data, held through stalls. |
| `pipe_sp_commit` | out | 1 | `stack_control` | Exactly-once stack commit for a successful ordinary operation. |

**Internal state and corner cases.** The complete internal bookkeeping set is `read_pending`, `read_done_latched`, `write_done_latched`, `stack_commit_done`, `pending_addr`, `latched_rdata`, `live_pipe`, `read_response_match`, `read_complete`, `write_complete`, `stall_int`, and `sp_complete_event`. `read_pending` records accepted-read ownership at the consumer; `pending_addr` matches response address. `read_response_match` requires pending, valid, and matching address. `read_done_latched` and `latched_rdata` preserve completion/data after the one-cycle response disappears. `write_done_latched` prevents replay after `Write_Accepted`; `stack_commit_done` prevents repeated SP updates. `live_pipe` is valid, not killed, not interrupt-owned, and not reset. Reads stall until response; stores do not wait for a read response and complete on accepted write. Response capture is independent of `mem_advance`, so a held MEM stage does not lose data. On kill, stage invalidation, interrupt ownership, or retirement, transaction bookkeeping is cleared under the source's stated conditions.

### 2.4 `frame_vector_path.vhd`

**Purpose and role.** Selects the RAM address and write payload for ordinary memory operations, stack operations, software/hardware interrupt frames and vectors, and exposes RTI restoration fields.

| Signal | Direction | Width | Source / destination | Description |
|---|---:|---:|---|---|
| `saved_ccr` | in | 4 | interrupt controller | CCR snapshot packed into an interrupt frame. |
| `saved_return_pc` | in | 12 | interrupt controller | Return/resume PC packed into frame. |
| `int_idx` | in | 1 | saved INT index | Selects software vector 2 or 3. |
| `vector_select` | in | 2 | interrupt controller | `00` none, `01` IRQ vector 1, `10` software vector 2+index. |
| `l_s_addr` | in | 12 | EX2/MEM | Effective address for ordinary LDD/STD. |
| `sp_mem_addr` | in | 12 | stack control | Current SP or SP+1 physical address. |
| `mem_addr_select` | in | 2 | `mem_stage` mux | `00` L/S, `01` SP, `10` vector; other values select zero. |
| `st_data` | in | 32 | EX2/MEM | Ordinary store/push payload. |
| `seq_pc` | in | 12 | EX2/MEM | CALL return address, zero-extended for memory write. |
| `int_frame` | out | 32 | `mem_stage` / RAM write-data mux | `{16'b0, saved_ccr, saved_return_pc}`. |
| `vector_addr` | out | 12 | RAM address mux | Selected vector word address. |
| `mem_addr` | out | 12 | Data/INT request address | Address chosen from L/S, SP, vector. |
| `mem_wdata_select` | in | 2 | `mem_stage` mux | `00` ST_Data, `01` zero-extended Seq_PC, `10` INT frame. |
| `mem_wdata` | out | 32 | Data/INT request write data | Selected payload. |
| `ram_read_data` | in | 32 | data-access controller | Captured RAM word for RTI unpacking. |
| `rti_pc` | out | 12 | WB / central recovery input | `ram_read_data[11:0]`. |
| `rti_ccr` | out | 4 | CCR restore input | `{1'b0, ram_read_data[14:12]}`; reserved bit 3 is zero. |

**Internal state and corner cases.** `vector_addr_int` and `int_frame_int` are combinational aliases. IRQ chooses address 1; software INT index 0/1 chooses address 2/3. Frame write is 32 bits with high 16 bits zero. RTI uses a word returned by the synchronous read path and extracts only the defined PC/CCR bits. The address and write-data selector codes must match Decode/EX2/MEM and the arbiter integration.

### 2.5 `interrupt_controller.vhd`

**Purpose and role.** Serializes software INT and external IRQ service. It snapshots PC/CCR/index, requests the frame write and vector read, waits for the owned response, emits recovery/consume events, and provides the IRQ admission fence and resume-PC tracking.

| Signal | Direction | Width | Source / destination | Description |
|---|---:|---:|---|---|
| `clk` | in | 1 | processor clock | Rising-edge state updates. |
| `reset` | in | 1 | reset controller | Synchronous active-high reset. |
| `older_kill` | in | 1 | recovery / MEM qualification | Prevents killed software INT from starting. |
| `sw_int_valid` | in | 1 | serialized MEM instruction | Live software INT request. |
| `sw_int_seq_pc` | in | 12 | EX2/MEM | Software INT return PC. |
| `sw_int_idx` | in | 1 | EX2/MEM | Software vector selector bit. |
| `current_ccr` | in | 4 | CCR state | Snapshot for the pushed frame. |
| `intr` | in | 1 | external IRQ pin | Asynchronous source, synchronized internally. |
| `final_halted` | in | 1 | halt controller | Prevents hardware IRQ service after final HLT. |
| `stages_empty` | in | 1 | top-level / pipeline | All relevant older work drained, including incomplete operations/SWAP. |
| `fetch_idle` | in | 1 | Fetch / M1 tracker | No queued, partial, or outstanding Fetch work remains. |
| `partial_header` | in | 1 | Fetch assembly | W1 exists and needs its W2 to complete. |
| `w1_outstanding` | in | 1 | Fetch request tracker | A pre-fence first-word request is still outstanding. |
| `boot_pc_load` | in | 1 | reset/bootstrap | Initializes resume frontier. |
| `boot_pc` | in | 12 | bootstrap | Initial application PC. |
| `packet_fire` | in | 1 | Fetch admission | A complete packet crossed the admission boundary. |
| `candidate_seq_pc` | in | 12 | Fetch candidate | Sequential PC for admitted packet. |
| `pred_taken` | in | 1 | predictor / Fetch | Selects predicted PC instead of sequential PC. |
| `pred_pc` | in | 12 | predictor / Fetch | Predicted target used for resume tracking. |
| `recovery_valid` | in | 1 | central recovery selector | Older selected recovery updates the resume frontier. |
| `recovery_pc` | in | 12 | central recovery selector | Target of that older recovery. |
| `int_write_accepted` | in | 1 | M1 arbiter | Actual accepted interrupt frame write. |
| `int_read_accepted` | in | 1 | M1 arbiter | Actual accepted vector read. |
| `int_resp_valid` | in | 1 | owner-qualified response tracker | INT-owned vector response is valid. |
| `int_resp_data` | in | 32 | synchronous RAM / tracker | Vector word associated with valid response. |
| `int_busy` | out | 1 | hazard control / MEM wrapper | Controller active; contributes to global hold. |
| `int_active` | out | 1 | arbiter and stack control | Exclusive controller ownership of shared memory/SP controls. |
| `irq_drain` | out | 1 | Fetch admission | Fence new instruction starts while IRQ drains. |
| `irq_allow_w2` | out | 1 | Fetch sequencer | Allows the missing W2 for already-started work. |
| `int_write_req` | out | 1 | M1 arbiter | Frame-write request. |
| `int_read_req` | out | 1 | M1 arbiter | Vector-read request. |
| `int_sp_we` | out | 1 | stack control | Controller stack write enable, tied to frame-write phase. |
| `int_sp_addr_sel` | out | 1 | stack control | Controller selects current SP address. |
| `int_sp_update_sel` | out | 2 | stack control | Controller update code; frame push decrements. |
| `int_sp_commit` | out | 1 | stack control | Commit on accepted frame write. |
| `int_vector_select` | out | 2 | frame/vector mux | Selects IRQ vector 1 or software vector 2/3. |
| `int_idx_saved` | out | 1 | frame/vector mux | Latched software INT index. |
| `saved_return_pc` | out | 12 | frame builder | Latched return/resume PC. |
| `saved_ccr` | out | 4 | frame builder | Latched CCR snapshot. |
| `int_load_pc` | out | 1 | central recovery / WB | Vector response has completed; recovery is valid. |
| `int_load_pc_value` | out | 12 | central recovery | Target PC loaded from vector response. |
| `sw_int_consume` | out | 1 | Decode/ID | One-shot software INT consumption event. |
| `drain_resume_pc` | out | 12 | MEM/top-level/debug | Resume frontier captured at IRQ drain completion. |
| `irq_pending` | out | 1 | top-level / debug | Latched synchronized IRQ edge awaiting service. |

**Internal state and corner cases.** The five-state FSM is `idle`, `push_frame`, `read_vec`, `wait_vec`, `complete`. `irq_sync_1`, `irq_sync_2`, and `irq_previous` implement synchronization/edge detection; the pending state is currently named `irq_pending_reg` in the RTL and drives output `irq_pending`. `drain_active`, `admission_frontier_pc`, and `drain_resume_pc_reg` track the fence and correct resume boundary. `saved_pc_reg`, `saved_ccr_reg`, `saved_idx_reg`, `serving_irq`, and `vector_pc_reg` hold interrupt context.

Software INT starts only from idle with a live valid and no older kill; it snapshots its own `Seq_PC`, CCR, and index, writes the frame, reads M[2+index], and consumes once in `complete`. Hardware IRQ rising edges are latched even while another edge/service-clear event occurs; a fresh edge has priority over pending clear. IRQ asserts `irq_drain` before ownership, allows a required W2 when `partial_header` or `w1_outstanding` is true, and does not claim the RAM until `stages_empty`, `fetch_idle`, no partial header, and no outstanding W1 are all true. Resume tracking uses the actual predicted target for taken admissions and lets an older recovery override a younger boundary. `int_load_pc` is shared by IRQ/software service; `sw_int_consume` is software-only.

### 2.6 `input_interface.vhd`

**Purpose and role.** Option B EX1 sampler for the external IN port. Its output becomes the 32-bit `Input_Data` pipeline payload.

| Signal | Direction | Width | Source / destination | Description |
|---|---:|---:|---|---|
| `clk` | in | 1 | processor clock | Sample/freeze state updates on rising edge. |
| `reset` | in | 1 | reset controller | Synchronous active-high clear. |
| `ex1_valid` | in | 1 | ID/EX1 register | Valid EX1 instruction. |
| `io_read` | in | 1 | decoded EX1 control | Identifies IN. |
| `ex1_older_kill` | in | 1 | EX2 recovery/kill path | Suppresses a wrong-path IN. |
| `ex1_advance` | in | 1 | hazard control | Indicates EX1 can transfer/advance. |
| `in_port` | in | 32 | external input pins | Asynchronous/current IN_PORT value. |
| `input_data` | out | 32 | EX1/EX2 `Input_Data` field | Live first sample or frozen held sample. |

**Internal state and corner cases.** `sample_data` stores the sample and `sample_done` marks a sample taken while EX1 is held. With valid IN and no kill, the output is live from `in_port` until the first sampling edge; when `ex1_advance='0'`, the sample is frozen and later external changes are ignored. Advance, invalid/non-IN, reset, or `ex1_older_kill` clears the hold state. Kill also makes the combinational output zero so a wrong-path IN cannot reach its pipeline register.

### 2.7 `hazard_control.vhd`

**Purpose and role.** Option B HDU: used-source RAW/late-result stalls, serialization, SWAP two-phase issue, shared stage advance/hold, and age-prioritized recovery flushes. The team entity is `hazard_control` (the top integration plan does not call it `hdu`).

**Generic.** `g_in_forward_from_ex1_ex2 : boolean := false`; enables an early IN-use path only when the top-level really forwards EX1/EX2 `Input_Data`. Loads remain late either way.

| Signal | Direction | Width | Source / destination | Description |
|---|---:|---:|---|---|
| `if_id_valid` | in | 1 | IF/ID | Decode entry validity. |
| `if_id_rsrc1` | in | 3 | Decode | A-source register ID. |
| `if_id_rsrc2` | in | 3 | Decode | B-source register ID. |
| `if_id_use_a` | in | 1 | Decode | Whether this instruction consumes source A. |
| `if_id_use_b` | in | 1 | Decode | Whether this instruction consumes source B. |
| `id_is_serializing` | in | 1 | Decode | Current instruction is RET/RTI/INT/HLT class. |
| `id_is_swap` | in | 1 | Decode / SWAP controller | Current instruction has two micro-ops. |
| `swap_phase` | in | 1 | SWAP controller | `0`: first micro-op; `1`: second/consuming micro-op. |
| `id_micro_ready` | in | 1 | Decode / operand readiness | Current micro-op may issue. |
| `id_ex1_valid` | in | 1 | ID/EX1 | Older producer valid. |
| `id_ex1_rd` | in | 3 | ID/EX1 | Older destination register. |
| `id_ex1_regwrite` | in | 1 | ID/EX1 | Producer writes a GPR. |
| `id_ex1_is_mem_read` | in | 1 | ID/EX1 | Load result is late. |
| `id_ex1_io_read` | in | 1 | ID/EX1 | IN result is late unless early forwarding is enabled. |
| `id_ex1_is_serializing` | in | 1 | ID/EX1 | Older serializing instruction marker. |
| `ex1_ex2_valid` | in | 1 | EX1/EX2 | Older producer valid. |
| `ex1_ex2_rd` | in | 3 | EX1/EX2 | Older destination register. |
| `ex1_ex2_regwrite` | in | 1 | EX1/EX2 | Producer writes a GPR. |
| `ex1_ex2_is_mem_read` | in | 1 | EX1/EX2 | Load result is late. |
| `ex1_ex2_io_read` | in | 1 | EX1/EX2 | IN result is late unless early forwarding is enabled. |
| `ex1_ex2_is_serializing` | in | 1 | EX1/EX2 | Older serializing instruction marker. |
| `ex2_mem_valid` | in | 1 | EX2/MEM | Older producer valid. |
| `ex2_mem_rd` | in | 3 | EX2/MEM | Older destination register. |
| `ex2_mem_regwrite` | in | 1 | EX2/MEM | Producer writes a GPR. |
| `ex2_mem_is_mem_read` | in | 1 | EX2/MEM | Load result classification. |
| `ex2_mem_io_read` | in | 1 | EX2/MEM | IN result classification. |
| `ex2_mem_result_ready` | in | 1 | MEM completion | Whether its late result is ready. |
| `ex2_mem_is_serializing` | in | 1 | EX2/MEM | Older serializing instruction marker. |
| `mem_data_stall` | in | 1 | MEM / DAC | Ordinary memory transaction still incomplete. |
| `int_busy` | in | 1 | interrupt controller | Controller transaction holds shared pipeline. |
| `stop_if` | in | 1 | Decode/HALT/fence | Blocks new IF/ID intake. |
| `wb_return_commit` | in | 1 | WB recovery | Oldest return/RTI recovery event. |
| `mem_int_recovery` | in | 1 | MEM/INT | Interrupt recovery event. |
| `ex2_branch_recovery` | in | 1 | EX2 branch unit | Branch misprediction recovery. |
| `if_predicted_redirect` | in | 1 | Fetch/predictor | Fetch-side predicted redirect. |
| `if_id_advance` | out | 1 | IF/ID register | Load/consume permission for IF/ID. |
| `id_ex1_advance` | out | 1 | ID/EX1 register | Shared downstream advance, blocked by global hold. |
| `ex1_ex2_advance` | out | 1 | EX1/EX2 register | Shared downstream advance. |
| `ex2_mem_advance` | out | 1 | EX2/MEM register | MEM-stage advance. |
| `mem_wb_advance` | out | 1 | MEM/WB register | WB-stage advance. |
| `if_id_flush` | out | 1 | IF/ID register | Kills ID entry for WB/MEM/EX2 recovery. |
| `id_ex1_flush` | out | 1 | ID/EX1 register | Kills younger ID/EX1 entry for WB/MEM/EX2 recovery. |
| `ex1_ex2_flush` | out | 1 | EX1/EX2 register | Flushes for WB or MEM recovery. |
| `ex2_mem_flush` | out | 1 | EX2/MEM register | Flushes for WB return. |
| `mem_wb_flush` | out | 1 | MEM/WB register | Held low in this design; WB payload completion is tracked separately. |
| `fetch_flush` | out | 1 | Fetch | Redirect/flush signal including IF prediction. |
| `id_micro_fire` | out | 1 | Decode/SWAP controller | A Decode micro-op issued. |
| `id_consumes` | out | 1 | IF/ID/SWAP controller | Complete architectural instruction leaves Decode. |
| `id_insert_bubble` | out | 1 | ID/EX1 control | Inserts bubble for RAW/serialization stall when not globally held. |
| `hazard_stall` | out | 1 | Decode/status | RAW or serialization stall indicator. |

**Internal state and corner cases.** Combinational internal signals are `raw_stall_int`, `serial_stall_int`, `global_hold`, `wb_wins`, `mem_int_wins`, `ex2_branch_wins`, `if_pred_wins`, `recovery_kills_id`, `any_older_valid`, `older_serializing`, `id_ready`, `can_advance_ifid`, `id_micro_fire_int`, and `id_consumes_int`. There is no state register. RAW checks are gated by `if_id_use_a/b`; R0 is treated like every other destination. The default Option B path stalls on an unready IN producer in ID/EX1 or EX1/EX2. A valid serializing ID instruction waits for all older valids; younger instructions wait while an older serializing instruction remains. SWAP phase 0 can fire while `id_consumes='0'`, holding IF/ID; phase 1 fires and consumes. Global hold is `mem_data_stall OR int_busy`.

The flush masks implement WB > MEM INT > EX2 branch > IF redirect. WB return flushes through EX2/MEM, MEM INT flushes younger work through EX1/EX2, EX2 branch flushes IF/ID and ID/EX1 but not itself, and IF prediction only asserts `fetch_flush`. A directed flush is not gated by `Advance` in the receiving pipeline register; register implementations must preserve reset/flush/load/hold priority.

### 2.8 `mem_stage.vhd`

**Purpose and role.** Option B structural MEM wrapper. It composes output, stack, data-access, frame/vector, and interrupt modules; maps the unified M1 response bus to DATA- and INT-qualified valid signals; selects RAM requests; and forms MEM/WB outputs. The input sampler is upstream in EX1.

**Generics.** `g_owner_data_code : std_logic_vector(1 downto 0) := "10"`; `g_owner_int_code := "11"`. They configure the team enum adapter codes used for response demultiplexing.

| Signal | Direction | Width | Source / destination | Description |
|---|---:|---:|---|---|
| `clk` | in | 1 | processor clock | Shared clock. |
| `reset` | in | 1 | reset controller | Synchronous active-high reset. |
| `mem_valid` | in | 1 | EX2/MEM | Current MEM instruction valid. |
| `mem_advance` | in | 1 | hazard control | MEM stage retirement/advance. |
| `older_kill` | in | 1 | central recovery | Suppresses younger MEM effects. |
| `l_s_addr` | in | 12 | EX2/MEM EA | LDD/STD effective address. |
| `alu_result` | in | 32 | EX2/MEM | ALU result forwarded to WB. |
| `st_data` | in | 32 | EX2/MEM | Store/OUT data. |
| `seq_pc` | in | 12 | EX2/MEM | CALL/software-INT sequence PC. |
| `int_idx` | in | 1 | EX2/MEM | Software INT index. |
| `rd` | in | 3 | EX2/MEM | Destination register metadata. |
| `is_mem_read` | in | 1 | EX2/MEM control | Ordinary read/stack-pop/return request. |
| `is_mem_write` | in | 1 | EX2/MEM control | Ordinary write/stack-push/call request. |
| `io_read` | in | 1 | EX2/MEM control | Selects Option B carried IN data into `ld_data`. |
| `io_write` | in | 1 | EX2/MEM control | Enables OUT side effect. |
| `mem_addr_sel` | in | 1 | EX2/MEM control | Low selector bit for L/S versus SP address. |
| `mem_wdata_sel` | in | 1 | EX2/MEM control | Low selector bit for ST_Data versus Seq_PC. |
| `sp_we` | in | 1 | EX2/MEM control | Ordinary stack update enable. |
| `sp_addr_sel` | in | 1 | EX2/MEM control | `0` SP address, `1` SP+1. |
| `sp_update_sel` | in | 2 | EX2/MEM control | Ordinary increment/decrement code. |
| `is_int` | in | 1 | EX2/MEM control | Software INT classification. |
| `is_ret_rti` | in | 1 | EX2/MEM/WB metadata | RET/RTI WB control. |
| `is_rti` | in | 1 | EX2/MEM/WB metadata | RTI restore control. |
| `is_hlt` | in | 1 | EX2/MEM/WB metadata | HLT completion control. |
| `regwrite` | in | 1 | EX2/MEM | GPR write control. |
| `memtoreg` | in | 1 | EX2/MEM | WB result-source control. |
| `ex2_mem_input_data` | in | 32 | EX2/MEM Option B payload | Carried EX1 IN sample. |
| `current_ccr` | in | 4 | CCR state | Context snapshot for INT/IRQ frame. |
| `intr` | in | 1 | external IRQ input | External interrupt request. |
| `final_halted` | in | 1 | halt controller | Blocks IRQ service after final halt. |
| `data_read_accepted` | in | 1 | M1 arbiter | Actual Data read acceptance. |
| `write_accepted` | in | 1 | M1 arbiter | Actual ordinary Data write acceptance. |
| `resp_valid` | in | 1 | M1 response tracker | Unified response-valid. |
| `resp_owner` | in | 2 | M1 response tracker / enum adapter | Owner code; meaningful only when valid. |
| `resp_addr` | in | 12 | M1 response tracker | Accepted read address tag. |
| `resp_data` | in | 32 | synchronous RAM / tracker | Registered response word. |
| `int_write_accepted` | in | 1 | M1 arbiter | Actual controller frame-write acceptance. |
| `int_read_accepted` | in | 1 | M1 arbiter | Actual controller vector-read acceptance. |
| `stages_empty` | in | 1 | pipeline/top-level | All older/incomplete work drained. |
| `fetch_idle` | in | 1 | Fetch / M1 tracker | Fetch queue/header/outstanding-read idle indication. |
| `partial_header` | in | 1 | Fetch assembly | Admitted W1 needs W2. |
| `w1_outstanding` | in | 1 | Fetch request tracker | W1 request is still outstanding. |
| `boot_pc_load` | in | 1 | bootstrap | Initializes interrupt resume tracking. |
| `boot_pc` | in | 12 | bootstrap | Initial/resume PC. |
| `packet_fire` | in | 1 | Fetch admission | Complete packet accepted by IF/ID boundary. |
| `candidate_seq_pc` | in | 12 | Fetch candidate | Sequential boundary PC. |
| `pred_taken` | in | 1 | predictor | Chooses predicted target for admitted packet. |
| `pred_pc` | in | 12 | predictor | Predicted target. |
| `recovery_valid` | in | 1 | central recovery selector | Selected older recovery marker used for resume tracking. |
| `recovery_pc` | in | 12 | central recovery selector | Selected recovery target. |
| `data_read_req` | out | 1 | M1 arbiter | Ordinary Data read request. |
| `data_write_req` | out | 1 | M1 arbiter | Ordinary Data write request. |
| `data_addr` | out | 12 | M1 Data request input | Selected ordinary/stack address. |
| `data_wdata` | out | 32 | M1 Data request input | Selected ordinary/stack write word. |
| `int_read_req` | out | 1 | M1 arbiter | Interrupt vector read request. |
| `int_write_req` | out | 1 | M1 arbiter | Interrupt frame write request. |
| `int_addr` | out | 12 | M1 INT request input | Selected controller address. |
| `int_wdata` | out | 32 | M1 INT request input | Selected controller write word. |
| `int_busy` | out | 1 | hazard control | Controller busy/global hold input. |
| `int_active` | out | 1 | M1 arbiter / stack control | Exclusive controller ownership indication. |
| `irq_drain` | out | 1 | Fetch sequencer | Fence signal blocking new W1 admissions. |
| `irq_allow_w2` | out | 1 | Fetch sequencer | Allows required W2 for pre-fence partial packet. |
| `irq_pending` | out | 1 | top-level / debug | Latched IRQ pending state. |
| `irq_resume_pc` | out | 12 | top-level / debug | Captured drain resume boundary. |
| `int_recovery_valid` | out | 1 | central recovery selector | INT/IRQ vector recovery validity. |
| `int_recovery_pc` | out | 12 | central recovery selector | INT/IRQ vector target PC. |
| `sw_int_consume` | out | 1 | ID/Decode | One-shot software INT consume event. |
| `sp_value` | out | 32 | top-level / WB / debug | Architectural SP. |
| `out_port` | out | 32 | top-level output | Registered OUT value. |
| `mem_data_stall` | out | 1 | hazard control | Ordinary Data transaction incomplete. |
| `mem_stall` | out | 1 | pipeline / hazard control | `mem_data_stall OR int_busy`. |
| `mem_done` | out | 1 | MEM/WB control | Valid non-INT MEM completion, not killed or stalled. |
| `mem_load_data` | out | 32 | debug / load path | Raw captured Data response. |
| `ld_data` | out | 32 | MEM/WB | IO_Read selects carried IN; otherwise selects memory load data. |
| `rti_pc` | out | 12 | WB / recovery path | PC extracted from RTI frame. |
| `rti_ccr` | out | 4 | CCR restore path | CCR extracted from RTI frame with bit 3 zero. |
| `wb_alu_result` | out | 32 | MEM/WB | Pass-through ALU result. |
| `wb_rd` | out | 3 | MEM/WB | Pass-through destination ID. |
| `wb_regwrite` | out | 1 | MEM/WB | RegWrite qualified by `wb_valid`. |
| `wb_memtoreg` | out | 1 | MEM/WB | Pass-through result-source control. |
| `wb_is_ret_rti` | out | 1 | MEM/WB | RET/RTI metadata qualified by valid completion. |
| `wb_is_rti` | out | 1 | MEM/WB | RTI metadata qualified by valid completion. |
| `wb_is_hlt` | out | 1 | MEM/WB | HLT metadata qualified by valid completion. |
| `wb_valid` | out | 1 | MEM/WB | Same completion qualification as `mem_done`. |

**Internal structure and corner cases.** `mem_stage` is structural, with no local FSM. Its internal nets are `int_busy_int`, `int_active_int`, `irq_drain_int`, `irq_allow_w2_int`, `irq_pending_int`, `irq_resume_pc_int`, `int_read_req_int`, `int_write_req_int`, `int_sp_we_int`, `int_sp_addr_sel_int`, `int_sp_update_sel_int`, `int_sp_commit_int`, `int_vector_select`, `int_idx_saved`, `saved_return_pc`, `saved_ccr`, `int_load_pc`, `int_load_pc_value`, `sw_int_consume_int`, `pipe_sp_commit_int`, `sp_mem_addr_int`, `selected_mem_addr`, `selected_mem_wdata`, `mem_addr_select_int`, `mem_wdata_select_int`, `int_frame_int`, `vector_addr_int`, `rti_pc_int`, `rti_ccr_int`, `mem_load_data_int`, `ld_data_int`, `data_read_req_int`, `data_write_req_int`, `data_resp_valid_int`, `int_resp_valid_int`, `sw_int_valid_int`, `mem_data_stall_int`, `mem_stall_int`, `mem_done_int`, and `wb_valid_int`. Unified response qualification is `resp_valid AND resp_owner=DATA/INT`; response address/data feed the corresponding consumers. Data and INT request bundles share the selected address/write-data nets and are mutually exclusive by controller ownership/request phase. `mem_stall` is `mem_data_stall OR int_busy`; `mem_done` is valid, not killed, unstalled, and not software INT. `wb_regwrite` and special WB control bits are gated with completion. As in every wrapper, the top-level must supply true arbiter acceptance pulses and the response tracker's captured owner/address timing; tying acceptance to request is valid only for the no-wait testbench model.

## 3. ModelSim VHDL-93 compilation and bug-fix changelog

### Resolved RTL/compiler issues

1. **IRQ pending state/output separation (`vcom-1294` class).** The output port is `irq_pending`; the internal pending register must have a different identifier and the output must be driven from that register. The current RTL uses `irq_pending_reg` and `irq_pending <= irq_pending_reg`. The successful final transcript contains no `vcom-1294`; the collision was resolved before that pass. (The earlier checklist wording called the internal register `irq_pending_int`; the checked-in source name is `irq_pending_reg`.)
2. **Non-static VHDL-93 port actual (`vcom-1436`).** Replaced `sw_int_valid => mem_valid and is_int` in `u_interrupts` with the intermediate concurrent signal `sw_int_valid_int <= mem_valid and is_int`, then mapped `sw_int_valid => sw_int_valid_int`.
3. **Component interface alignment (`vcom-1484` class).** Formal declarations and named associations were checked against the team contract. `stack_control` uses `int_stack_active`, `pipe_sp_we/addr_sel/update_sel/commit`, `int_sp_we/addr_sel/update_sel/commit`, `sp_value`, and `sp_mem_addr`. `interrupt_controller` uses `pred_taken`, `pred_pc`, `recovery_valid`, and `recovery_pc`. `mem_stage` distinguishes those selected-recovery inputs from its `int_recovery_valid/int_recovery_pc` outputs. The final compiler transcript showed no `vcom-1484`; this was interface alignment/verification, not an error reported by the successful run.
4. **Compile dependencies (`vcom-11` class).** For a deterministic manual build, use the dependency-safe order below, compiling the testbench last. The successful `run_member4.do` transcript compiled the source globs alphabetically (common modules first, then Option B, then TB) and also reported zero errors. No `vcom-11` appeared. The leaf common modules have no interdependencies; `mem_stage` must follow the common entities it instantiates, and the testbench must follow every instantiated entity.

```text
rtl/common/stack_control.vhd
rtl/common/output_interface.vhd
rtl/common/data_access_control.vhd
rtl/common/frame_vector_path.vhd
rtl/common/interrupt_controller.vhd
rtl/option_b_in_in_ex1/input_interface.vhd
rtl/option_b_in_in_ex1/hazard_control.vhd
rtl/option_b_in_in_ex1/mem_stage.vhd
tb/tb_member4_opt_b.vhd
```

### Testbench and runner fixes

- Removed a duplicate `int_active` declaration in `tb_member4_opt_b.vhd`; it is one signal shared by the controller and stack-owner connection.
- Added `int_stack_active <= int_active` in the bench so accepted controller frame writes actually select the interrupt SP controls.
- Refined the nested software-INT / hardware-IRQ RTI expectation. Software INT 1 leaves its frame on the stack; the later IRQ pushes below it. IRQ RTI therefore increments SP from `0x00000FFD` to `0x00000FFE`, not to `0x00000FFF`.
- Added acceptance/no-replay/completion assertions for read and write transactions, and a `mem_stage` wrapper test proving a FETCH-owned response cannot complete a DATA load.
- Updated `run_member4.do` to find the project root via `MEMBER4_PROJECT_DIR` when ModelSim's Tcl `pwd` does not preserve the workspace path, compile in VHDL-93 mode, recreate the local work library after cleanup, and fail if the bench does not set `test_done`.

## 4. Verification results and top-level integration checklist

### ModelSim regression result

The final successful run used Intel FPGA ModelSim 2020.1 in command-line mode (`vsim -c`, `vcom -93`) with `MEMBER4_PROJECT_DIR` set to `outputs`. It compiled 8 RTL files plus the testbench (9 VHDL units total), all with 0 errors and 0 warnings. The simulation ended with `PASS: Option B Member 4 self-checking regression` at 1308 ns. The transcript is `sim/run_member4.log`.

The self-checking cases cover:

- EX1 IN first sample, external IN_PORT changes during EX1 hold, and wrong-path IN suppression on an older kill.
- One-shot OUT through MEM hold and suppression of a fresh wrong-path OUT.
- LDD/STD/PUSH/POP/CALL/RET/RTI using a one-cycle registered RAM model, no read replay, Write_Accepted completion, stack values, and one-time SP updates.
- Software INT vectors 2/3, external synchronized IRQ edge detection, IRQ drain/W2 allowance, resume PC selection, frame/vector sequencing, and RTI PC/CCR restoration with CCR[3]=0.
- DATA versus FETCH response-owner qualification at the `mem_stage` wrapper boundary.
- RAW load-use on R0, SWAP phase-0 hold/issue and phase-1 consume, serialization class for RET/RTI/INT/HLT, and WB > MEM > EX2 > IF flush masks.

This is an M4 module-level regression with a simulated no-wait acceptance interface and one-cycle synchronous read response. It does not instantiate the team's final processor top, actual M1 arbiter/tracker, external Fetch assembly, or FPGA RAM primitive. The scalar interfaces and owner-code adapter remain integration points until the shared package and M1 transport RTL are connected.

### Top-level integration checklist

- [ ] Compile `rtl/common/` once, then compile **only** `rtl/option_b_in_in_ex1/`; do not compile both option folders because they define the same entity names.
- [ ] Instantiate `input_interface` in EX1. Carry `input_data[31:0]` through EX1/EX2 and EX2/MEM, and map it to `mem_stage.ex2_mem_input_data`. Connect `io_read` so MEM `ld_data` selects that payload for IN.
- [ ] Keep `hazard_control` as the entity name. Use the same valid/ready/used-source conventions for IF/ID, ID/EX1, EX1/EX2, and EX2/MEM metadata; map `if_id_flush` into the IF/ID register.
- [ ] Map `data_read_req`, `data_write_req`, `data_addr[11:0]`, `data_wdata[31:0]`, `int_active`, `int_read_req`, `int_write_req`, `int_addr[11:0]`, and `int_wdata[31:0]` to M1 arbitration. Feed back **actual** `data_read_accepted`, `write_accepted`, `int_read_accepted`, and `int_write_accepted` pulses.
- [ ] Return one registered `resp_valid/resp_owner/resp_addr/resp_data` bundle per accepted read. Hold owner/address tags from acceptance; qualify DATA and INT replies; do not kill older DATA responses on younger Fetch redirects or stop response capture during pipeline hold.
- [ ] Map `resp_owner` through the top-level `mem_owner_t` adapter. Current defaults assume BOOT=`00`, FETCH=`01`, DATA=`10`, INT=`11`; verify/set `g_owner_data_code` and `g_owner_int_code` if the enum representation differs.
- [ ] Wire `SP_WE`, address/update selectors, and `pipe_sp_commit` consistently. Ensure one physical write acceptance drives a one-shot SP commit; ordinary reads commit stack movement only after the matching response completes.
- [ ] Connect IRQ drain signals: `irq_drain` blocks new W1, `irq_allow_w2` allows the already-started incomplete long instruction, `partial_header` and `w1_outstanding` describe Fetch work, `fetch_idle` includes queues/headers/outstanding reads, and `stages_empty` includes all pipeline valids and SWAP/incomplete transactions.
- [ ] Feed `boot_pc_load/boot_pc`, `packet_fire/candidate_seq_pc/pred_taken/pred_pc`, and central selected `recovery_valid/recovery_pc` into resume tracking. Route `int_recovery_valid/int_recovery_pc` back through the single central recovery selector.
- [ ] Route `rti_pc/rti_ccr` to WB/CCR restore with the reserved CCR bit masked to zero. Keep software `sw_int_consume` one-shot and independent of global `Advance`.
- [ ] Confirm `older_kill` reaches every side-effect owner at the committing edge; pipeline flushes must not block older WB or discard a valid older Data response.
- [ ] Re-run the M4 regression after integration, then add joint tests for the real M1 arbiter/tracker, Fetch W1/W2 drain, redirects with outstanding responses, and full processor execution.
