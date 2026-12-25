# VHDL verification

Run from the project root with ModelSim on PATH. Compile the hardware as VHDL-93 and the benches as VHDL-2008 using the supplied scripts.

```powershell
vsim -c -do "do sim/run_all_available.do"
```

The [regression script](../sim/run_all_available.do) reads the [Quartus source list](../quartus/processor.qsf) and launches 12 simulations. The [component harness](tb_component_regression.vhd) runs seven benches concurrently. Check the child PASS messages as well as the simulator exit status.

| Coverage | Bench |
| --- | --- |
| Integrated program, IRQ and reset timing | [Processor](tb_processor.vhd) |
| Logic operations and flags | [Logic program](tb_logic_program.vhd) |
| Forwarding and operand selection | [ALU forwarding](tb_alu_forward.vhd), [EX1 operands](tb_ex1_operand_share.vhd) |
| RAM ownership and fetch queue | [RAM tracker](tb_ram_tracker.vhd), [fetch](tb_fetch.vhd) |
| Stack, I/O and interrupt entry | [Memory and I/O](tb_memory_io.vhd), [interrupt PC](tb_irq_pc.vhd) |
| Register writes and SWAP | [Register file](tb_register_file.vhd), [SWAP](tb_swap_area.vhd) |

For a focused fetch check, run `vsim -c -do "do sim/fetch.do"`. It uses [fetch_fixture.hex](../programs/fetch_fixture.hex) and [fetch_fixture.mif](../programs/fetch_fixture.mif). These images deliberately exercise boot, word assembly and redirects. The integrated processor uses [integration.asm](../programs/integration.asm).

The optional PowerShell command `./quartus/check_fetch.ps1` runs Quartus analysis on individual fetch and memory units with `quartus_map` on PATH. Use the [full build](../docs/reports/README.md) for device utilization and timing.
