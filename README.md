# Computer Architecture Project F26

CMPS 301, Cairo University, Fall 2026. Team project to implement a 32-bit, six-stage pipelined processor in VHDL.

## Project status

Member 2, Member 3, and Member 4 RTL is being integrated under `RTL/`. The shared package and execution/MEM boundary work are in progress; the processor top and Member 1 Fetch/memory transport are not present yet, so a full processor build is not available.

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

Quartus Prime Lite 16.1 (16.1.0.196), Cyclone V support, device `5CSEMA5F31C6`, default compiler settings. Simulation commands and the assembler interface will be documented when implemented.

## Team workflow

Keep `main` for integrated work. Create a short-lived branch for each task and open a pull request for another teammate to review. Read [CONTRIBUTING.md](CONTRIBUTING.md) before making changes.

Agree on the instruction encoding, component interfaces, memory timing and reset behavior before implementing dependent modules. Record decisions and open specification questions in [docs/design-decisions.md](docs/design-decisions.md).

## Milestones

- Phase 1, week 11: instruction formats, processor diagram, control design, pipeline registers and hazard solutions.
- Phase 2, week 13: integrated VHDL processor, assembler, simulation setup, reports and Quartus evidence.

Both submissions are through Google Classroom, with discussion/demo during the regular lab. A complete working processor is required; standalone modules do not earn credit for a nonworking processor.
