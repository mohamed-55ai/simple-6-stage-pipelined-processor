# Static processor integration | 15 December 2026

This document records the integration baseline. See the [optimization results](AREA_RESULTS.md) for the current datapath, source layout and measurements.

This local design combines the team tree at `mergefiles/d25d527` with the fetch and memory modules from `M.REDA/df96313`. The source root is RTL. [Build commands](../README.md) use the Quartus file list for ModelSim as well.

## Interfaces

- [processor.vhd](../RTL/processor.vhd) contains the processor wrapper and processor_core. The wrapper exposes CLK, reset, interrupt and the two 32-bit ports. The core adds observation signals for self-checking simulation.
- [isa_pkg](../RTL/Common/isa_pkg.vhd) supplies the sole opcode and packet definitions. Fetch calls is_two_word_instruction. The RAM owner enum stays private to memory_controller.
- The PC retains the team's existing 12-bit word-address wraparound with zero extension to 32 bits. Boot reads M[0]. CALL saves the address after both words. INT saves the address after one word. Confirm these conventions with the teaching assistant before submission.
- The arbiter multiplexes INT and DATA requests. The registered owner of the previous read selects the response. DATA uses 10 and INT uses 11. Fetch discards stale responses on older recovery. Local prediction clears younger fetch work without cancelling the admitted packet.
- Decode registers both source-use bits with the selected register IDs. EX1 uses those IDs to read the register file and forwards the youngest matching result, including WB collisions. The hazard controller delays consumers of loads and IN until the producer is ready. The input sample follows the EX1/EX2 and EX2/MEM records. SWAP phase 1 ignores the phase-0 write in EX1/EX2 and recovers the original F1 from MEM, WB or the register file. A simulation assertion checks the value against phase 0.
- WB return takes priority over interrupt recovery and EX2 correction. The EX2/MEM register consumes a completed software INT during the pipeline hold. HLT stops fetch early and becomes final at WB.

## Interrupt regression

An external interrupt injected at cycle 46 originally left R0 at 2 instead of 3. A software interrupt started while the external interrupt was draining. The saved drain PC remained tied to the old path while the software interrupt loaded its vector. [interrupt_controller](../RTL/memory/interrupt_controller.vhd) now resets the drain state on service entry. A pending external interrupt takes a fresh checkpoint after the redirect.

## Reproducible checks

Run the commands in the root README. The two programs use separate images from the Member 1 fetch fixture.

| Check | Expected result |
|---|---|
| tb_ram_tracker and tb_fetch | Both pass with the shared package |
| tb_member2_3_4_regression | Seven independent completion messages |
| [tb_processor](../tb/tb_processor.vhd) | Baseline plus IRQ injection at each cycle from 1 through 50. OUT emits 77 then 42. SP returns to 4095. Five memory writes plus one per external interrupt. HLT holds the PC. |
| [tb_logic_program](../tb/tb_logic_program.vhd) | OUT emits FFFFFFFA once. The skipped store never commits. CCR ends at 2. |
| Python unittest discovery | Eight tests. The image check reassembles both programs, checks the committed images and verifies the reference results. Together the reference traces execute all 29 opcodes. |

This checks selected final states and events. It does not prove every instruction sequence or every interrupt alignment. The combined unit harness exceeds the recommended ModelSim Starter Edition design size. Its individual assertions still run.

## FPGA build

From the quartus directory, run `quartus_sh --flow compile processor`. The project targets Cyclone V 5CSEMA5F31C6 with a provisional 20 ns clock. The selected RAM image is programs/integration.mif. Build outputs go to build/processor. The assignment specifies Quartus Prime Lite 16.1.0.196. The installed toolchain used here is 20.1.1.720.

Physical pin locations and external I/O delays depend on the board connections. Review those assignments before programming any hardware.

### Local build result

Quartus Prime Lite 20.1.1 completed the full static build on 15 December 2026 with 0 errors and 17 warnings. The fitter used 1,263 ALMs, 1,251 registers and 16 M10K blocks for 131,072 bits. The generated processor.sof is a build artifact. All 67 pins lack exact location assignments. Do not load this image on a board until the pinout and electrical settings are verified.

The worst reported clock setup slack was +4.905 ns and hold slack was +0.165 ns at 50 MHz. External paths remain incompletely constrained. These figures cover constrained paths only. Repeat the build in the required 16.1 installation for submission.

Local evidence under build/processor includes processor.flow.rpt, processor.fit.summary, processor.fit.rpt and processor.sta.summary. The full regression transcript is build/run_all_available.log. These generated files are excluded from version control.
