# 32-bit Von Neumann processor

**Six-stage pipeline · VHDL · Intel Cyclone V**

CMPS 301 — Computer Architecture, Cairo University, Fall 2026

[Microarchitecture](RTL/README.md) · [Instruction set](assembler/README.md) · [Simulation](docs/SIMULATION.md) · [Hazards](docs/HAZARDS.md) · [FPGA results](docs/reports/README.md) · [Phase 1 design changes](docs/design-decisions.md)

The processor executes 29 instructions using eight 32-bit registers and a single 4,096-word RAM. Fetch and data access share one port. Forwarding keeps dependent arithmetic moving, while the controller stalls instructions that need a pending load.

[![Six pipeline stages with PC recovery, operand forwarding and shared instruction and data memory](docs/assets/datapath.png)](RTL/README.md)

## Run your first program

From the repository root, use Python 3.11 or later to generate a ModelSim macro. No third-party Python packages are required.

```powershell
python tools/modelsim/make_sim.py programs/examples/Branch.asm
```

In ModelSim, select **Tools → Tcl → Execute Macro** and open `generated_sim/Branch/run.do`. The [branch program](programs/examples/Branch.asm) exercises conditional jumps, subroutines and software interrupts. Look for these lines in the transcript.

```text
OUTPUT 0000FFFF
OUTPUT 00000080
DONE 112 IN 7 SP 00000FFF F 0
```

The last line confirms seven input reads, a restored stack pointer and cleared flags. [Try the other four programs](docs/SIMULATION.md) or [assemble your own](assembler/README.md).

## Architecture

| Stage | What happens |
| --- | --- |
| [IF](RTL/if/fetch_stage.vhd) | Fetch one or two words and select the predicted next PC. |
| [ID](RTL/decode/id_stage.vhd) | Decode register fields and decide when the instruction can issue. |
| [EX1](RTL/execution/ex1_stage.vhd) | Select forwarded operands, execute ALU operations and sample input. |
| [EX2](RTL/execution/ex2_stage.vhd) | Resolve jumps, update condition flags and compute effective addresses. |
| [MEM](RTL/memory/mem_stage.vhd) | Arbitrate access to data, stack frames and interrupt vectors. |
| [WB](RTL/wb/wb_stage.vhd) | Commit register writes and handle returns and halt. |

**Shared RAM.** Reads and writes use the rising edge. Each read carries an owner tag so fetch can distinguish an instruction from a data or interrupt response.

**Control flow.** The static predictor follows the sequential path for JZ, JN and JC. JMP and CALL use the encoded target. On recovery, older instructions take priority over younger redirects.

**Interrupts.** Four words at the bottom of memory select reset, external IRQ, INT 0 and INT 1 targets. Interrupt entry saves the resume PC and flags in one stack word. RTI restores both.

[Follow a load from fetch to writeback](RTL/README.md#follow-a-load-through-the-core) · [Inspect the integrated core](RTL/processor.vhd)

## Instruction set

| Family | Mnemonics |
| --- | --- |
| Control and flags | `NOP` `HLT` `SETC` |
| I/O and registers | `IN` `OUT` `MOV` `SWAP` `LDM` |
| Arithmetic and logic | `NOT` `INC` `ADD` `SUB` `AND` `IADD` `CMP` `SHR` `SHL` |
| Memory and stack | `LDD` `STD` `PUSH` `POP` |
| Jumps and calls | `JZ` `JN` `JC` `JMP` `CALL` `RET` |
| Interrupts | `INT` `RTI` |

See the [encoding guide](assembler/README.md#first-word) for bit fields, instruction lengths and worked examples.

## Verification

```powershell
python -m unittest discover -s verification/tests
vsim -c -do "do sim/run_all_available.do"
```

The [GitHub Actions workflow](.github/workflows/verify.yml) runs the Python checks and generates all five macros. ModelSim and Quartus run locally.

The first command checks the assembler, reference model, memory images and saved traces. The second runs the VHDL benches with ModelSim on PATH. Look for `PASS tb_processor`, `PASS tb_logic_program` and zero errors.

| Check | Coverage |
| --- | --- |
| [Integration](tb/tb_processor.vhd) | Baseline execution, 50 interrupt timings and 80 reset timings |
| [Forwarding](tb/tb_alu_forward.vhd) | 110,592 operand selection cases |
| [ALU equivalence](tb/tb_alu_equivalence.vhd) | 6,720 vectors |
| [Example traces](verification/tests/test_example_traces.py) | Five saved ModelSim runs compared with the ISA model |

## FPGA implementation

The measured design uses the [iterative shifter](RTL/execution/alu.vhd) to trade extra cycles on some shifts for lower logic usage. The table reports the static processor with the supplied project settings.

| Device | ALMs | Registers | M10Ks | DSPs | Clock constraint |
| --- | ---: | ---: | ---: | ---: | ---: |
| Cyclone V 5CSEMA5F31C6 | **711** | 857 | 16 | 0 | 50 MHz |

Quartus Prime Lite 20.1.1 compiled the design with default optimization and reported minimum setup and hold slack of **+6.701 ns** and **+0.122 ns**. The course specifies Lite 16.1.0.196. That version was unavailable for this run, so the course result still needs verification. [Flow Summary](docs/reports/flow-summary.png) · [Build details](docs/reports/README.md)

Open [processor.qpf](quartus/processor.qpf) in Quartus or run the following with `quartus_sh` on PATH.

```powershell
cd quartus
quartus_sh --flow compile processor
cd ..
```

Check the summaries and `processor.sof` under `build/processor/`. Assign all 67 pins and constrain external I/O timing before programming a board.

## Repository guide

| Area | Start here |
| --- | --- |
| Hardware | [RTL tour](RTL/README.md) · [Core](RTL/processor.vhd) · [ISA definitions](RTL/Common/isa_pkg.vhd) |
| Software | [Assembler](assembler/README.md) · [Programs](programs/) · [Macro generator](tools/modelsim/make_sim.py) |
| Testing | [Testbenches](tb/) · [Simulation scripts](sim/) · [Reference model](verification/reference_model.py) |
| Engineering | [Quartus project](quartus/) · [Documentation](docs/README.md) · [Contributing](CONTRIBUTING.md) |
