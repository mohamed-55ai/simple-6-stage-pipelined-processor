# Simulation guide

Run commands from the [project root](../README.md). The assembler uses Python's standard library. ModelSim needs VHDL-93 for the hardware and VHDL-2008 for the testbenches.

## Run a program

```powershell
python tools/modelsim/make_sim.py programs/examples/Memory.asm
```

In ModelSim, select **Tools → Tcl → Execute Macro** and open `generated_sim/Memory/run.do`. The macro compiles the hardware, loads the program and displays the waveform. For this example, check that R5 reaches `000007F5` and SP returns to `00000FFF`. Memory.asm has no OUT instruction.

The waveform displays CLK, Reset, Interrupt, PC, SP, Flags, IN.port, OUT.port and R0 through R7 individually. The generator selects the input sequence by filename. Values below are hexadecimal and appear in consumption order.

| Example | IN values | What to inspect |
| --- | --- | --- |
| [OneOperand](../programs/examples/OneOperand.asm) | `E 10` | Register changes and flags |
| [TwoOperand](../programs/examples/TwoOperand.asm) | `6 20` | ALU operands and results |
| [Memory](../programs/examples/Memory.asm) | `10FE19 21FFFF E5F320 600` | Stack order and load-after-store behavior |
| [Branch](../programs/examples/Branch.asm) | `30 50 100 300 FFFF FFFF 400` | OUT emits `0000FFFF` then `00000080` |
| [BranchPrediction](../programs/examples/BranchPrediction.asm) | None | Control flow and final OUT of `00000301` |

Read `REG`, `CCR` and `OUTPUT` in the transcript. A `DONE` line records completion, consumed inputs, stack pointer and flags. Compare the trace with the program's intended behavior. The [Python comparison](../verification/tests/test_example_traces.py) checks the saved traces against the ISA model. Run ModelSim separately to test hardware edits.

## Use a custom program

1. Save your source under `programs/` with a new filename. Use explicit hexadecimal prefixes such as `0x200` to keep addresses unambiguous.
2. Pass its project-relative path to the generator. For an unknown filename, supply the IN values when prompted. Press Enter for a program with no IN instructions.
3. Keep the generated macro, memory image, listing and VHDL files together. Regenerate them after changing the source, editing RTL or moving the project. The macro records absolute paths.

Custom programs receive no automatic IRQ pulses. The special `test3.asm` profile schedules interrupts after the first OUT of `0x70`. Its default delays are 20, 51 and 83 decimal cycles.

## Run the regression

```powershell
python -m unittest discover -s verification/tests
vsim -c -do "do sim/run_all_available.do"
```

The [regression script](../sim/run_all_available.do) reads the Quartus source list and compiles into `work/`. For the integration waveform, start a fresh ModelSim GUI in the project root after the regression and enter `do sim/processor_wave.do` in the Transcript pane.

## Refresh checked-in memory images

Run these commands only after changing the corresponding program. Review the resulting image changes alongside the assembly source.

```powershell
python assembler/assembler.py programs/integration.asm -o programs/integration.hex --mif programs/integration.mif
python assembler/assembler.py programs/logic.asm -o programs/logic.hex
```
