> Original Member 1 plan. The [integrated processor](INTEGRATION.md) uses the shared ISA package and the static predictor.

# Member 1: Fetch, bootstrap, and shared-memory transport

Revised 2026-12-12, Africa/Cairo. The five RTL units and two benches now have [standalone results and run instructions](../tb/MEMBER_1.md). The system-level scenarios below remain integration requirements.

## Files you must write

| Proposed file | Responsibility |
| --- | --- |
| `RTL/memory/unified_ram.vhd` | Single-port synchronous RAM, image initialization and registered output |
| `RTL/memory/memory_controller.vhd` | Arbitration, acceptance, response tracking and routing |
| `RTL/if/fetch_stage.vhd` | PC controller, fetch sequencing, FIFO, credits, assembly and predictor interface |
| `RTL/pipeline/pipeline_registers.vhd` | Complete packet storage and Valid control |
| `quartus/processor.qpf`, `quartus/processor.qsf`, `quartus/processor.sdc` | Quartus target/project, clock constraints, resource evidence |

Also deliver the two testbenches below, memory images, repeatable commands, traces and synthesis evidence.

## Your responsibility and boundaries

Use the five files above for all eight component plans, the IF wrapper and IF/ID. Keep named internal sections for each responsibility. Each register has one writer. Member 2 connects the five entities in the processor top and provides the shared ISA package. Fetch sequencing remains logically part of the CU. The older ten-file split and the Page 7 transfer-only wait states are superseded.

**Read path** — The PC supplies the word address. The Fetch unit requests a word. The controller selects one owner and drives RAM. RAM data and the controller's registered tag arrive together. The FIFO supplies the oldest word to assembly. The predictor sees a complete candidate and IF/ID captures it on acceptance.

## Interfaces with the other members

| Peer | Receive | Provide | Integration check |
| --- | --- | --- | --- |
| Member 2 | Shared types, ID_Consumes, Stop_IF including live HLT, winning Recovery_Valid and Recovery_PC, directed IFID_Flush via top | Boot status and IF/ID packet | Consumption depends on the current ID entry. Only the winning recovery reaches the PC. |
| Member 3 | Pred_PC, Pred_Taken, Pred_Valid for the candidate | Complete, W1, W2, Fetch_PC, Seq_PC, Packet_Fire | Prediction uses the header address. A held candidate cannot redirect twice. |
| Member 4 | Serialized MEM/INT requests, INT_Active, IRQ_Fence, hazard permissions through top | Owner-specific accepts, replies, Partial_Header, Fetch_Idle, admitted next PC and recovery events | Member 4 retains stalled Data results, prevents replay, tracks IRQ resume state and qualifies service. |

### Signal conventions

All five entities use rising-edge CLK. Reset is active high and sampled on rising edges by control state. Inhibit RAM access while Reset is high. All unmarked controls are one bit. Addresses are 12 bits, words are 32 bits. Use the package definitions for opcodes, is_two_word_instruction and packet fields. The owner type is private to memory_controller. The following names define the Member 1 wiring contract. Peers must map their package and top-level names before integration.

## 1. Unified RAM

| Inputs | Outputs | Storage |
| --- | --- | --- |
| CLK, RAM_EN, RAM_WE, Address[11:0], WriteData[31:0] | ReadData[31:0] | 4096 words and one registered output |

| EN | WE | Edge action | ReadData after edge |
| --- | --- | --- | --- |
| 0 | X | Hold memory | Hold |
| 1 | 0 | Read one word | Selected word |
| 1 | 1 | Write one word | Hold |

One word-addressed port, no wait states and no array reset. Treat output as unavailable until a valid read. A write at E0 is visible to a read accepted at E1 and consumed at E2. No additional output register. Load the image before reset. Reserve 000–003 hex for reset, IRQ, INT0 and INT1. Coordinate a 4096-line, eight-hex-digit-per-word simulation image and equivalent Quartus MIF with Member 2. Compare both images word by word. The assembler owns layout checks.

## 2. Memory controller

| Interface | Inputs | Outputs |
| --- | --- | --- |
| System and boot | Reset, RUN_Enable, Boot_Req | Boot_Accepted, BootResp_Valid |
| Fetch | Fetch_Req, Fetch_Address[11:0], Recovery_Kill | Fetch_Accepted, FetchResp_Valid |
| Member 4 | INT_Active, Data_Read_Req, Data_Write_Req, Data_Address[11:0], Data_WriteData[31:0] | Data_Read_Accepted, Data_Write_Accepted, INT_Read_Accepted, INT_Write_Accepted, DataResp_Valid, INTResp_Valid |
| RAM | RAM_ReadData[31:0] | RAM_EN, RAM_WE, RAM_Address[11:0], RAM_WriteData[31:0] |
| Shared reply | Registered tag and RAM output | Resp_Data[31:0], Resp_Address[11:0] |

Member 4 multiplexes ordinary and controller requests. INT_Active reserves the port only after serialization. IRQ pending or draining alone cannot reserve it. Reject simultaneous read and write requests, inhibit access and assert an error. The first matching row wins.

| Condition | Port action |
| --- | --- |
| Reset | Disabled and metadata invalidated |
| Before RUN | BOOT read at zero on Boot_Req, otherwise idle |
| INT_Active | INT operation if requested, otherwise idle |
| Ordinary Data request | DATA operation |
| Eligible Fetch request | FETCH read |
| Otherwise | Idle |

A selected operation is accepted on the enabled edge. Write_Accepted means RAM_EN AND RAM_WE. Read_Accepted means RAM_EN AND NOT RAM_WE with a selected read. Qualify each acceptance with the current owner. A write completes immediately. A denied operation has no completion or SP update. Keep the request stable until acceptance or authorized cancellation.

**One-cycle tracking.** At E0 register the accepted read owner (FETCH 00, DATA 01, BOOT 10, INT 11), address and Valid in parallel with RAM. At E1 the consumer samples E0 data and metadata, even if E1 selects another owner or writes. Idle/write creates no new read tag. Run tracking through stalls. Route by registered Valid and owner, gate all replies on reset, and suppress stale FETCH on Recovery_Kill only. Never feed local prediction into this gate. No extra kill register is needed with one slot, same-edge stale suppression and blocked wrong-path issue. Revisit this if latency changes.

Member 4 sets Pending on acceptance, captures a held reply, and retains Done until departure if necessary. Never replay a held store or issue a read again on its response edge. INT and ordinary Data have separate acceptance pulses.

## 3. PC controller

**Inputs** — Reset, Boot_Accepted, BootResp_Valid, Resp_Data[31:0], Fetch_Accepted, Recovery_Valid, Recovery_PC[11:0], Pred_Redirect, Pred_PC[11:0].

**Outputs** — Req_PC[31:0], Fetch_Address[11:0], Boot_Req, RUN_Enable. RUN_Enable means bootstrap completed. Stop_IF gates ordinary Fetch independently so final halt cannot restart bootstrap.

| State | Action | Transition |
| --- | --- | --- |
| RESET_HOLD | Disable normal requests and clear PC | Release reset → BOOT_REQ |
| BOOT_REQ | Request M[0] | On Boot_Accepted → BOOT_WAIT |
| BOOT_WAIT | No repeat request | On BootResp_Valid load low 12 bits and enter RUN |
| RUN | Permit normal operation | Stay until reset |

Reset from any state restarts RESET_HOLD. Apply the first applicable PC update below, even during downstream stall.

| Priority | Event | New PC |
| --- | --- | --- |
| 1 | Reset | Zero |
| 2 | Owned boot response in BOOT_WAIT | Vector low 12 bits |
| 3 | Selected older recovery in RUN | Recovery_PC |
| 4 | Accepted taken prediction | Pred_PC |
| 5 | Fetch_Accepted | (Req_PC + 1) modulo 4096 |
| 6 | Otherwise | Hold |

Zero-extend every loaded address. Member 2 selects the oldest live recovery, including returns, vectors and branch corrections. A local hold never masks it. A denied request holds its address absent a higher-priority event. The PC advances one word per acceptance regardless of instruction length.

## 4. Fetch unit

**Inputs** — Reset, RUN_Enable, FetchResp_Valid, Resp_Data[31:0], Resp_Address[11:0], IFID_Valid, ID_Consumes, Stop_IF, Recovery_Valid, IFID_Flush, IRQ_Fence, Pred_PC[11:0], Pred_Taken, Pred_Valid. Fetch_Accepted drives the PC controller directly. Its alignment with Fetch_Req is checked at the testbench boundary.

**Outputs** — Fetch_Req, Complete, Fetch_W1[31:0], Fetch_W2[31:0], Fetch_PC[11:0], Seq_PC[11:0], Packet_Fire, Pred_Redirect, Fetch_Idle, Partial_Header. Route candidate and prediction fields together to IF/ID. Expose the admitted next address through the top to Member 4.

### FIFO and credits

The optimized FIFO retains both slots and stores only the head address. The second address follows the head by one word modulo 4096. Redirects clear stale entries. See the [measured results](AREA_RESULTS.md) for the resulting register count.

Use a 44-bit head (word and accepted address), a 32-bit second word and a 2-bit count. Entry 0 is oldest. If empty, bypass the returning live Fetch word directly. Save it in entry 0 when blocked. Header storage is separate. For ordinary operation, Push means a live returning word and Pop consumes the oldest available word.

| Count | Neither | Push only | Pop only | Push and pop |
| --- | --- | --- | --- | --- |
| 0 | Hold | Store first → 1 | Underflow | Bypass → 0 |
| 1 | Hold | Append → 2 | Empty → 0 | Replace head → 1 |
| 2 | Hold | Overflow | Shift → 1 | Shift and append → 2 |

The last cell defines generic FIFO behavior. With one-cycle reservation, count 2 plus a live return is already a protocol violation. Assert that bound before movement.

- Returning_Fetch is the live registered FETCH reply at this edge, counted once. No other in-flight slot exists.
- Reserved_After_Pop = FIFO_Count + Returning_Fetch − Word_Pop. Require 0 through 2.
- Offer a new read only if Reserved_After_Pop < 2 and issue is permitted. After arbitration require Reserved_After_Pop + Fetch_Accepted ≤ 2.
- Compute credit before current acceptance. Never feed Fetch_Accepted back into Fetch_Req. Recovery, halt and predicted redirects discard younger words according to the event table below.

### Assembly and admission

Select the oldest word and its associated address A. Use W1[31:27] only while expecting W1. The shared long-opcode set in hex is 0C, 0E, 0F, 12, 13, 14, 15, 16, 17, 18, 19.

| Have_Header | Available word | Candidate or state change |
| --- | --- | --- |
| Either | None | Wait, preserve header |
| 0 | Short W1 | Complete with W2 zero, PC=A, Seq_PC=A+1 |
| 0 | Long W1 | Save W1 and A together, set Have_Header and pop once |
| 1 | Any word | Use saved W1/PC and full current W2, Seq_PC=saved PC+2 |

Wrap addresses modulo 4096. Require W2 address = saved PC+1 modulo 4096. Never decode W2. Capture a permitted header even with occupied IF/ID. Hold a blocked complete packet at the FIFO head. Clear a used header only on acceptance or cancellation.

- Can_Advance = empty IF/ID OR ID_Consumes.
- Complete depends on word availability and length independently of readiness.
- Cancel_Packet covers reset, pre-RUN, directed squash, winning recovery, Stop_IF and work outside the IRQ boundary. Apply the same eligibility check to Header_WE.
- Packet_Fire = Complete AND Can_Advance AND NOT Cancel_Packet.
- Word_Pop = Header_WE OR Packet_Fire. These events are mutually exclusive.
- Pred_Redirect = Packet_Fire AND Pred_Valid AND Pred_Taken.

Member 3 predicts Seq_PC for conditional branches in static mode and W2[11:0] for JMP/CALL. Pred_Valid marks JZ, JN, JC, JMP and CALL. Other instructions use Seq_PC with prediction flags clear. Serialize RET/RTI/INT through the team control path. Prediction fields describe the accepted candidate. Compute the proposal independently of Packet_Fire and qualify its effects only on fire.

## 5. IF/ID register

Inputs are CLK, Reset, IFID_Flush, Packet_Fire, ID_Consumes and the candidate payload. Output is the shared 103-bit IF/ID record. Feed its registered Valid back to Fetch.

| Fields | Bits |
| --- | ---: |
| W1 and W2 | 64 |
| PC, Seq_PC and Pred_PC | 36 |
| Pred_Taken, Pred_Valid and Valid | 3 |

| First applicable condition | Payload | Valid |
| --- | --- | --- |
| Reset or directed IFID_Flush | Ignore | 0 |
| Packet_Fire, including simultaneous consume | Capture all fields | 1 |
| ID_Consumes without replacement | Hold | 0 |
| Otherwise | Hold | Hold |

Clear Valid independently of payload. Every consumer must check Valid. ID_Consumes depends on the current stored instruction and issue permission, independently of incoming Packet_Fire. SWAP phase 0 holds the entry. Only successful phase 1 consumes it. During stall an empty entry may accept a packet. A directed squash overrides hold.

## Integration decisions

### Cancellation and priority

| Event | Current packet and IF/ID | Younger work and requests |
| --- | --- | --- |
| Reset | Clear all validity | Block access, restart boot and preserve RAM |
| Winning older recovery | Suppress killed packet, flush directed entries even during hold | Assert Recovery_Kill, clear stale FIFO/header, block old request and load winner |
| Live Decode HLT | Preserve HLT until consumed, then clear Valid without refill | Stop_IF on detection edge, discard younger Fetch and let older work finish |
| Accepted taken prediction | Capture the branch including a bypassed W2 | Clear younger queue after capture, block sequential issue on that edge and load target |
| ID or MEM hold | Retain occupied IF/ID unless consumed or flushed | Track replies, buffer up to credit limit |
| Final HLT | No further admission or IRQ service | Remain stopped until reset |

Member 2 qualifies live HLT against older kills. An older correction clears wrong-path early halt. Member 4 directs the necessary flushes through the top. Recovery_Kill comes from the selected older squash independently of the current Fetch candidate. A local prediction never gates its own returning word, Complete or Packet_Fire. Preserve older Data replies on every Fetch cancellation.

### IRQ boundary and resume address

Adopt the following bounded policy for Member 1. Coordinate it with the shared interrupt controller before integration.

1. Member 4 asserts IRQ_Fence before the first edge that forbids new W1 requests and holds it through drain. At that edge keep the current IF/ID, saved header and all live sequential words accepted on earlier edges, including the returning word. Count a same-edge packet admission once. Treat these words in order, even if two short words are buffered. Discard younger words made stale by a control transfer or HLT.
2. During the fence, forbid new sequential W1 requests. If a retained word becomes a long header, use any already queued or returning W2 first. Only when Have_Header is set and no word is queued or returning may Fetch request the missing W2 at saved PC+1. Hold through denial, stop issuing on acceptance and consume the single reply. With one-cycle RAM this rule may add a drain cycle. Never request a target W1 during drain.
3. Member 4 owns a 12-bit resume checkpoint. Initialize it from the boot vector. During normal execution update it on Packet_Fire to the next path actually followed (Pred_PC for a taken prediction, otherwise Seq_PC). Freeze that value at the fence, including any same-edge admission. Continue updating only for retained admissions and winning corrections. A single checkpoint suffices if updated in place. Never snapshot speculative Req_PC.
4. A winning older recovery overrides a simultaneous admission and replaces the checkpoint with the corrected next address, return or vector. A correctly predicted taken branch already recorded its target. Its resolution must not overwrite the checkpoint of a younger surviving packet. For CALL, the link saved on the stack remains Seq_PC.
5. During the fence derive Fetch_Idle from registered emptiness after the last transfer. Require no header, queued word, pending delivery or live FETCH tag. In this state no W2 request is possible. Keep the current arbiter decision out of the idle calculation to prevent feedback through INT_Active. Member 4 also checks IF/ID and all older stage valids before service. Only then reserve INT_Active, save the checkpoint and CCR, and read M[1]. Release the fence for handler execution after vector recovery. Committed HLT prevents service.

### Timing traces

Addresses are hexadecimal. Rows show accepted requests and replies sampled at the same rising edge. Assume ready Decode, no contention and a taken JMP. These are expected traces for future simulation.

| Edge | Accepted | Reply | Result after edge |
| --- | --- | --- | --- |
| E0 | None | None | Reset, empty IF/ID |
| E1 | None | None | Reset released, BOOT_REQ |
| E2 | BOOT 000 | None | BOOT_WAIT |
| E3 | None | Vector 100 | RUN, PC 100 |
| E4 | FETCH 100 | None | PC 101 |
| E5 | FETCH 101 | ADD at 100 | IF/ID ADD |
| E6 | FETCH 102 | LDM at 101 | Save header, consumed ADD clears Valid |
| E7 | FETCH 103 | Operand at 102 | IF/ID LDM, Seq_PC 103 |
| E8 | FETCH 104 | SUB at 103 | IF/ID SUB |
| E9 | FETCH 105 | JMP at 104 | Save header |
| E10 | None | Target 300 at 105 | IF/ID JMP, redirect once, no request for 106 |
| E11 | FETCH 300 | None | JMP consumed |
| E12 | FETCH 301 | MOV at 300 | IF/ID MOV |
| E13 | FETCH 302 | HLT at 301 | IF/ID HLT |
| E14 | None | Word at 302 | Discard younger reply, consumed HLT clears Valid |

**Backpressure example.** Hold short instruction 100 in IF/ID with 101 returning. Store 101 and accept 102. On the next edge store 102 and deny further issue. Once Decode consumes 100, deliver 101 and accept 103. On the following consume, deliver 102 and queue 103. No word is delivered twice.

**Owner change.** Accept FETCH 100, then DATA read 500, then DATA write 501 on consecutive edges. The second edge delivers FETCH 100 and the third delivers DATA 500. The write generates no following read response. Repeat with recovery on the third edge and verify DATA 500 survives.

### Storage and integration checklist

| Owner | Logical bits excluding RAM array |
| --- | ---: |
| RAM output | 32 |
| Memory controller tag, address and valid | 15 |
| PC and four-state bootstrap with binary encoding | 34 |
| FIFO, count and header including Have_Header (original estimate before address sharing) | 135 |
| IF/ID | 103 |
| Total | 319 |

This estimate excludes Member 4's checkpoint and the 131072-bit RAM array. Physical packing and FSM encoding depend on synthesis.

- Member 2 maps the package, opcode lengths, record, consume, stop and selected recovery signals. Confirm image formats with the assembler.
- Member 3 supplies the candidate prediction independently of acceptance. Check correct and incorrect predictions during drain.
- Member 4 maps the shared request bus and owner pulses, checkpoint and fence timing. Verify that INT_Active cannot block the last W2.
- Agree clock period before creating SDC. No peer sign-off, simulation or timing closure is implied by this plan.

## Implementation order

| Step | Work | Evidence required before moving on |
| --- | --- | --- |
| 1 | Review isa_pkg and publish the memory acceptance/response/owner contract | Members 2/4 agree widths, latency, and event meanings |
| 2 | Implement unified_ram and the tracker in memory_controller with controlled requester stimuli | Show aligned read replies. An idle or write edge may deliver a previous reply but generates none for the next edge. |
| 3 | Complete memory_controller arbitration and pc_controller bootstrap | One requester per edge; accepted write/read events are real; execution starts from M[0] |
| 4 | Complete pc_controller and fetch_unit including FIFO and assembly | Standalone mixed short/long stream works with a controllable consumer |
| 5 | Implement IF/ID and connect Member 2's readiness/consumption | Consume/refill/empty/hold/flush behavior works without loss or duplicate packets |
| 6 | Connect Member 3 prediction and Member 4 Data/IRQ contention | Recovery kills stale Fetch only; accepted replies survive stalls; IRQ partial-header case terminates |
| 7 | Provide Quartus project, target, and clock constraint; compile the real top with the team | Nonzero block-memory bits, resource/timing report, and programming-file generation are recorded |

Do not wait for the full Decode stage: unit tests should drive public request/ready interfaces directly. Use the assignment's Quartus Prime Lite 16.1.0.196 / Cyclone V 5CSEMA5F31C6 target and an agreed clock period rather than assuming a frequency from the diagram.

## Test files you must write

| Proposed test file | Required scope |
| --- | --- |
| `tb/tb_ram_tracker.vhd` | RAM edges, accepted read/write, owner/address pipeline, idle cycles, reset with a request pending |
| `tb/tb_fetch.vhd` | Short/long assembly, credits, hold/flush, prediction, IRQ-fence admission |

## Required tests and expected outcomes

You are the primary scenario owner for the following cases from the shared verification plan. Write reproducible inputs and expected results; Member 4 runs these in the system suite when applicable.

| Case IDs | Stimulus | Expected outcome |
| --- | --- | --- |
| V01 | Reset with M[0]=0x100, including opcode-like bits in the vector | PC loads the vector before instruction execution; initial SP is 0xFFF; old valids are cleared |
| V02, V03 | Long runs of short instructions, then long instructions | Best-case delivery intervals are one and two clocks after fill, respectively; report measured startup latency separately |
| V04 | W2 resembles HLT/INT or another legal opcode | W2 remains attached operand data and never becomes a standalone instruction |
| V05, V06 | Hold IF/ID; deliver an accepted reply while Advance=0; then consume/refill | Every packet arrives exactly once and in order; valid clearing is independent from data writes |
| V07 | Queue and reserve words, then stop the consumer | No overflow, missing word, or double-counted reservation |
| V08 | Redirect with W1/W2 reads pending while older Data work exists | Wrong-path Fetch is canceled; the older Data reply still reaches its owner |
| V09 | Deny a Fetch request for multiple clocks | Request address remains stable until acceptance |
| V52 | PC/address wrap and negative-offset boundary scenarios | Physical address arithmetic is modulo 4096; do not overwrite reserved vectors in executable image layout |

### Additional directed checks

| Bench | Stimulus | Required observation |
| --- | --- | --- |
| tb_ram_tracker | First/last location, write then read, disabled port, boot denial, reset during wait | Image retained, read latency one, no stray write, bootstrap restarts |
| tb_ram_tracker | INT exclusive idle, Fetch/Data contention, illegal simultaneous read/write | No port leakage, Data wins, illegal pair fails assertion without write |
| tb_fetch | Empty bypass, full queue release, held W2, back-to-back redirects | Stable blocked packet, valid credit bound, single redirect, no stale delivery |
| tb_fetch | IRQ with two queued short words, queued W2, denied missing W2 and older correction | Finish only retained work, no duplicate read, finite drain given eventual acceptance and readiness |
| tb_fetch and system | V44 correct JMP to 300 then IRQ before target admission, V45 partial CALL, V49 HLT | Resume 300, CALL link A+2, committed HLT blocks service |
| tb_fetch | SWAP phases, live HLT with younger reply, wrong-path HLT, flush during stall | No premature consume, refill or blocked squash |

### Joint tests you must support

- With Member 4: V27–V29 show one accepted load/store, no SP commit on denial, and no response loss under MEM hold; V45 shows IRQ does not strand a partial header.
- With Member 2: same-cycle early HLT blocks younger packet refill, consumed IF/ID.Valid clears, and reset/HALT recovery uses the correct PC path.
- With Member 3: early prediction preserves its branch packet, uses instruction-start PC, and does not repeat while the candidate is held.

## Assertions and completion criteria

Assert one live response owner at most, accepted-read/response alignment, FIFO reservation bounds, stable denied-request address, and no stale Fetch admission after recovery. Show IF/ID flush overriding hold and RAM/tracker activity continuing during pipeline stall.

Deliver the owned source/configuration files, both testbenches, example memory images, repeatable commands, expected/observed results, and a short memory timing trace. Provide synthesis evidence only after the real top compiles; compilation with placeholders is not acceptance. Resolve RAM-inference and timing warnings with the affected owner.
