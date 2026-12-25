# Six-stage processor area measurements | 16 December 2026

The local branch `optimization/area-reduction` starts at `M.REDA` commit `f880b88`. The static design uses the same 29 opcodes, six pipeline stages, two FIFO slots and 4096 × 32-bit shared RAM. The final tree contains 25 RTL files, down from 40.

## Project defaults

The first row uses the original 15 December full compilation. The second row is a fresh build of the selected RTL with the project's default parallelism. Both target Cyclone V 5CSEMA5F31C6 using Quartus Prime Lite 20.1.1.720 and the same 20 ns clock constraint.

| Build | ALMs | Registers | M10K | Worst setup (ns) | Worst hold (ns) |
|---|---:|---:|---:|---:|---:|
| Original | 1263 | 1251 | 16 | 4.905 | 0.165 |
| Final | 977 | 1067 | 16 | 5.371 | 0.123 |

**Savings at project defaults** came to 286 (22.6%) ALMs and 184 (14.7%) registers. The RAM still occupies 131,072 block memory bits.

## Controlled trials

Each trial used NUM_PARALLEL_PROCESSORS=1 in a separate copy. Run 00 rebuilds the unmodified RTL. Run 11 above restores project defaults. Fit results can vary with build settings. Compare changes within the same group. The decision rule favors fewer ALMs, then fewer registers on ties. Equal results permit readability improvements. Tests, positive constrained slack and the RAM checks are prerequisites.

| ID | Change | From | ALMs | Δ ALMs | Registers | Δ Reg | Setup ns | Hold ns | Decision |
|---|---|---|---:|---:|---:|---:|---:|---:|---|
| 00 | Original RTL | — | 1266 | 0 | 1251 | 0 | 5.076 | 0.170 | Baseline |
| 01 | Shared adder | 00 | 1054 | -212 | 1251 | 0 | 4.222 | 0.171 | Keep |
| 02 | Shared shifter | 01 | 1054 | 0 | 1251 | 0 | 5.504 | 0.137 | Keep |
| 03 | One MEM/WB word | 02 | 1024 | -30 | 1218 | -33 | 4.949 | 0.171 | Keep |
| 04 | Shared EX payload | 03 | 1009 | -15 | 1091 | -127 | 5.457 | 0.166 | Keep |
| 05 | Clear valid on flush | 04 | 1004 | -5 | 1091 | 0 | 5.970 | 0.153 | Keep |
| 06 | Control record | 05 | 1004 | 0 | 1091 | 0 | 5.970 | 0.153 | Keep |
| 07 | Grouped files, bypass ALU decoder | 06 | 1008 | +4 | 1091 | 0 | 4.909 | 0.161 | Reject |
| 08 | Sequential FIFO addresses | 06 | 985 | -19 | 1067 | -24 | 5.533 | 0.122 | Keep |
| 09 | Per-register write enable | 08 | 985 | 0 | 1067 | 0 | 5.533 | 0.122 | Keep |
| 10 | Grouped files, retain ALU decoder | 09 | 985 | 0 | 1067 | 0 | 5.533 | 0.122 | Keep |

Trial 07 cost four additional ALMs. Trial 08 therefore started from 06. Trial 10 kept the ALU decoder and grouped related design units into shared source files. The selected trial was 10. Relative to trial 00, it saved 281 (22.2%) ALMs and 184 (14.7%) registers. The changes to the register file made each write enable explicit without changing the measured cost.

## What changed in the datapath

1. **Arithmetic.** INC, ADD/IADD and SUB/CMP use one 33-bit sum. Subtraction uses the inverted operand and carry-in one. Inverting the resulting carry gives unsigned borrow. CMP updates flags without a register write.
2. **Shifts.** SHL reverses the input and output around the same right shifter used by SHR. The extra bit collects the outgoing carry. EX1 disables carry writes for zero shifts. Counts above 32 produce zero. The whole-design cost tied with the previous build even though the ALU's individual estimate fell.
3. **Writeback.** The MEM/WB word is selected before the boundary. RET and RTI explicitly select the popped stack word regardless of MemToReg. The record shrank from 73 bits to 40. A separate committed bit still prevents repeated writes.
4. **Shared execution data.** Each of EX1/EX2 and EX2/MEM now holds one 32-bit payload. IN chooses the sampled port value. OUT, PUSH and STD use forwarded store data. Arithmetic uses the ALU result. CALL still pushes seq_pc through its separate selector. The physical saving was 127 registers for the two boundaries.
5. **Flush and reset.** Invalidating a slot clears valid. Old payload bits can remain visible in a waveform. Ignore them whenever valid is low. ID/EX1 still clears reg_write at reset. The restart test checks SP, flags, register contents, output and subsequent program completion.
6. **Control.** Decode creates a typed downstream_ctrl_t containing 15 fields. Each stage forwards the record in one assignment. Stage-specific operands and valid remain separate. This refactor preserved the measured resources and clock slack.
7. **Fetch.** Both FIFO slots remain. The second entry stores only data because its address is the current head address plus one. The next sequential PC is also the last received word's address plus one, including W2. Assertions check address continuity. The contention test consumed 269 packets in 512 cycles before and after the change.

## Verification and reproduction

Each measured trial used a fresh directory containing the sources, the assembler images, the testbenches and the project files. Python unittest discovery ran eight tests. ModelSim ran twelve self-checking benches, counting the seven children of the team harness separately. The ALU test covers all 16 operation codes on boundary values and a deterministic set of arithmetic and shift inputs, for 6,720 vectors. The processor test checks a baseline program and 50 IRQ injection points. The final test suite also checks 80 reset timings and the RET target when MemToReg is low.

Run these commands from the repository root with Python, ModelSim and Quartus on PATH. Use a fresh label per run.

```sh
python verification/measure_area.py repeat_single
python verification/measure_area.py repeat_default --jobs 0
```

The script runs tests before compilation, checks individual completion markers, requires a programming file and records the Fitter and Timing Analyzer results. Each local directory under `build/area/<label>/` contains `sources.json`, `python.log`, `simulation.log`, `quartus.log`, `result.json` and the generated `build/processor/` reports. These files are excluded from Git. The measured final build is in `build/area/11_default/build/processor/`. The original `build/processor/` directory still contains the baseline.

## Scope

The assignment calls for Quartus Prime Lite 16.1.0.196. The installed version is 20.1.1.720. Repeat the default build on the required release for grading. Both setup and hold refer to the constrained 50 MHz clock paths. The final compile logged 0 errors and 17 warnings. Critical warning 169085 concerns all 67 pins, which have no exact location assignments. External I/O timing is incomplete. Verify them before hardware use. Passing this suite establishes coverage of the tested cases only. The course ranking also depends on the official programs and other teams' results.
