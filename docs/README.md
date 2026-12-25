# Engineering documentation

Start with the [project overview](../README.md), then use the [simulation guide](SIMULATION.md) to run a program or the [validation record](reports/README.md) to check measured results.

## Design references

- [Pipeline and control](../RTL/README.md) and [assembly language reference](../assembler/README.md)

- [Phase 1 design changes](design-decisions.md) · [Instruction control table](control-table.md) · [English project summary](Architecture_Project_F26_English_Summary.docx)
- [Instruction encoding and shared types](../RTL/Common/isa_pkg.vhd)
- [Pipeline registers](../RTL/pipeline/pipeline_registers.vhd) and [top-level connections](../RTL/processor.vhd)
- [Assembler](../assembler/assembler.py) and [reference model](../verification/reference_model.py)

## Earlier design work

These notes describe individual revisions. Resource counts depend on the revision, DSP usage, compiler options and memory mapping. Links to local build directories in historical reports require the original experiment outputs.

| Topic | Reports |
| --- | --- |
| Integration | [Stage integration](INTEGRATION.md), [fetch and memory](MEMBER_1_FETCH_MEMORY.md) |
| Resource usage | [Area trials](AREA_RESULTS.md), [RTL audit](RTL_AREA_AUDIT.md), [fitter options](FITTER_SETTINGS.md), [logic-only builds](LOGIC_ONLY_AREA.md) |
| Datapath | [Register reads](LATE_RF_RESULTS.md), [ALU and forwarding](ALU_FORWARDING.md), [register file and ALU](RF_ALU_LOGIC_TRIALS.md) |
| Control | [Interrupts](IRQ_FETCH_RESULTS.md), [opcodes](OPCODE_RESULTS.md), [stack pointer](STACK_POINTER_RESULTS.md) |
| Implementation | [Pipeline](PIPELINE_AREA.md), [memory and DSP blocks](MLAB_DSP_RESULTS.md), [shift mux](SHIFT_MUX_RESULTS.md), [shift counts](SHIFT_W2_ISOLATION.md) |
| Historical milestones | [676 to 655 ALMs](AREA_REDUCTION_676_TO_655.md), [676 to 641 ALMs](AREA_REDUCTION_676_TO_641.md) |

The [planning archive](archive/) preserves the original team handoffs and merge plan. Use the project README for current commands.
