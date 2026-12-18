# Computer Architecture Project F26

CMPS 301, Cairo University, Fall 2026. Team project to implement a 32-bit, six-stage pipelined processor in VHDL.

## Project status

The latest verified local build uses 620 ALMs, 717 registers, 3 DSP blocks and 16 M10Ks (131,072 block-memory bits). The [SWAP operand reuse report](docs/SWAP_OPERAND_REUSE_629.md) records the 629-ALM historical reference, fresh Quartus 20.1.1 fits and rejected reuse trial. The [cumulative area reduction report](docs/AREA_REDUCTION_676_TO_641.md) records the 676-to-641 progression and the later 641-to-637 forwarded-B reuse, with full regression metrics. The [direct W2 shift-count report](docs/SHIFT_W2_ISOLATION.md) records the preceding 655-to-641-ALM win and directed boundary checks. The [676-to-655 area reduction report](docs/AREA_REDUCTION_676_TO_655.md) records the preceding accepted sequence. The [RTL area audit](docs/RTL_AREA_AUDIT.md) records earlier ranked candidates and the targeted data-path review. See also the [Quartus settings comparison](docs/FITTER_SETTINGS.md), [shift and forwarding results](docs/SHIFT_MUX_RESULTS.md), [opcode and decoder trials](docs/OPCODE_RESULTS.md), [interrupt and fetch comparison](docs/IRQ_FETCH_RESULTS.md), [ALU and forwarding comparison](docs/ALU_FORWARDING.md), [MLAB and DSP results](docs/MLAB_DSP_RESULTS.md) and [pipeline address trials](docs/PIPELINE_AREA.md).

The [remote sync review](docs/REMOTE_SYNC_REVIEW_629.md) records the fetched branch differences and integration decisions.

See the [area and timing comparison](docs/AREA_RESULTS.md) for the optimization trials and their verification results. To repeat the full regression and Quartus build in a fresh directory, run `python verification/measure_area.py trial_name --jobs 0` to use project defaults. Choose a new name for each run.

The static-prediction processor integrates all six stages in [RTL/processor.vhd](RTL/processor.vhd). The [integration notes](docs/INTEGRATION.md) describe interface choices, tests and remaining checks.

### Run from the repository root

```sh
python -m unittest discover -s verification/tests
vsim -c -do "do sim/run_all_available.do"
```

The ModelSim script reads the RTL file order from quartus/processor.qsf. It compiles VHDL-93 RTL and VHDL-2008 testbenches. Look for both tb_processor and tb_logic_program PASS messages. For waveform inspection, use `do sim/processor_wave.do` in the ModelSim GUI after compilation.

Regenerate the integration images after editing assembly.

```sh
python assembler/assembler.py programs/integration.asm -o programs/integration.hex --mif programs/integration.mif
python assembler/assembler.py programs/logic.asm -o programs/logic.hex
```

## Requirements

- Von Neumann architecture with one shared 4096 x 32-bit synchronous memory.
- Eight 32-bit general-purpose registers, PC, SP and condition flags.
- Pipeline: Fetch, Decode, Execute 1, Execute 2, Memory, Write Back.
- Data forwarding, stalls, structural hazard handling and static branch prediction.
- Assembler, simulation programs, waveform scripts and Quartus compilation.
- M10K RAM inference and a nonzero Total block memory bits result.

The authoritative specification is [Architecture_Project_F26.pdf](Architecture_Project_F26.pdf). The English overview is in `docs/Architecture_Project_F26_English_Summary.docx`.

## Repository layout

| Path | Purpose |
| --- | --- |
| `RTL/` | Canonical synthesizable VHDL components, grouped by shared package, pipeline stage, and owner |
| `src/` | Legacy placeholder area; new RTL belongs under `RTL/` |
| `tb/` | VHDL testbenches |
| `assembler/` | Assembly to machine-code conversion |
| `programs/` | Assembly tests and required memory initialization files |
| `sim/` | Simulation setup and .do scripts |
| `quartus/` | Quartus project source files and constraints |
| `docs/` | ISA design, diagrams, reports and English summary |

## Required toolchain

Quartus Prime Lite 16.1 (16.1.0.196), Cyclone V support, device `5CSEMA5F31C6`, default compiler settings.

## Team workflow

Keep `main` for integrated work. Create a short-lived branch for each task and open a pull request for another teammate to review. Read [CONTRIBUTING.md](CONTRIBUTING.md) before making changes.

Agree on the instruction encoding, component interfaces, memory timing and reset behavior before implementing dependent modules. Record decisions and open specification questions in [docs/design-decisions.md](docs/design-decisions.md).

## Milestones

- Phase 1, week 11: instruction formats, processor diagram, control design, pipeline registers and hazard solutions.
- Phase 2, week 13: integrated VHDL processor, assembler, simulation setup, reports and Quartus evidence.

Both submissions are through Google Classroom, with discussion/demo during the regular lab. A complete working processor is required; standalone modules do not earn credit for a nonworking processor.
