# Pipeline and memory results on new_processor

The working tree starts at 9ac15bb4f8bf66f581edd6645305921e1a7719db. The initial commit reported 728 ALMs. The selected q715 RTL matches the previous staticq build at all 28 synthesis input hashes, including the QSF, SDC and integration MIF. That full Quartus Lite 20.1.1.720 fit measured 715 ALMs, 830 registers, zero DSPs, zero MLAB bits and 16 M10Ks for 131072 unified RAM bits. At 20 ns, minimum CLK setup slack was 6.008 ns and hold slack was 0.124 ns. Local copies of the prior evidence are in [verified715](../build/verified715/processor.fit.summary).

## Signal use

| Instruction | EX1/EX2 base | W2 | MEM data source |
|---|---|---|---|
| LDD | Forwarded A, low 12 bits | Offset | RAM response |
| STD | Forwarded A, low 12 bits | Offset | Forwarded B in payload |
| POP, RET, RTI | Unused | Unused | RAM response |
| CALL, INT | Unused | CALL target | Separate sequential PC |
| IN | Unused | Unused | Sampled payload |
| Arithmetic, SWAP | Unused | Full immediate or shift count in EX1 when required | ALU payload |

A blocked fetch head cannot be a long header, which is always consumed immediately. The second slot therefore contains W1. Its unused bits 17 through 1 never have to feed W2. The candidate keeps these bits from the original blocked response and checks them against the head in simulation. The core uses distinct base and sequential PC fields and the existing memory-stage writeback selector. The lockstep memory protocol, EX1 forwarding from xm.payload and static branch recovery are preserved.

## Reproduction

Run from this worktree with ModelSim Starter 2020.1 and Quartus Lite on PATH. Local ref728 is the pristine new_processor snapshot. Choose a fresh area label for repeated builds.

~~~powershell
$env:Path = "D:/quartus/quartus/bin64;D:/quartus/modelsim_ase/win32aloem;" + $env:Path
python verification/measure_area.py repeat_q715 --jobs 0 --compare ref728
python verification/compare_fetch.py --reference 9ac15bb
python verification/compare_pipeline.py ref728
~~~

All five snapshots passed eight Python tests, 21 ModelSim markers and the same 132 performance cases. The q715 candidate also matched the branch baseline for 5144 fetch packets and 161 stress runs across 20746 clocks. The test checks R0 through R7, PC, SP, flags, output, store and output commits and HALT. It varies input data, injects IRQs and resets, and exercises a conditional branch targeting fall-through. The 50 MHz check covers the internal clock. Pin assignments, board I/O timing and physical operation remain unverified.

## Fresh fits on 19 December 2026

Quartus Lite 20.1.1 Build 720, Cyclone V 5CSEMA5F31C6, AREA, project defaults for seed and parallelism, 20 ns CLK and integration.mif. All rows used zero DSP and zero MLAB bits. The 16 M10Ks held only the 4096 x 32 unified RAM.

| Run | Datapath | ALMs | Delta vs ref728 | Registers | Setup ns | Hold ns |
|---|---|---:|---:|---:|---:|---:|
| ref728 | Original new_processor | 728 | +0 | 832 | 6.939 | 0.121 |
| queued | Separate buffered W2 bits | 730 | +2 | 815 | 5.465 | 0.122 |
| split | Queued with separate base and sequential PC | 723 | -5 | 827 | 6.001 | 0.120 |
| bus | Queued with a single MEM bus | 720 | -8 | 815 | 5.969 | 0.122 |
| q715 | Separate base and PC, memory-stage WB selection and explicit prediction inputs | 715 | -13 | 830 | 6.008 | 0.124 |

The selected fit saves 13 ALMs and leaves a gap of 65 to 650. CLK setup slack dropped by 0.931 ns while still meeting 50 MHz. All 67 pins lack exact location assignments. See the [fresh fit](../build/area/q715/build/processor/processor.fit.rpt), [timing](../build/area/q715/build/processor/processor.sta.summary) and [simulation](../build/area/q715/simulation.log).
