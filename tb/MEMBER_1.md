# Member 1 verification and wiring

Run from the project root in PowerShell. ModelSim needs VHDL-2008. The standalone commands use the minimal [package contract](standalone/isa_pkg.vhd) until src/common/isa_pkg.vhd exists. Compile only one package. Never add the standalone package to the final project.

```powershell
New-Item -ItemType Directory -Force build/member1 | Out-Null
vsim -c -l build/member1/simulation.log -do "do sim/member1.do"
./quartus/check_member1.ps1 -MapExe D:/quartus/quartus/bin64/quartus_map.exe
```

ModelSim writes tb_ram_tracker.wlf and tb_fetch.wlf under build/member1. Inspect the two PASS lines in simulation.log. The Quartus script generates independent analysis projects in the same directory. The check_*.map.rpt files describe individual entities.

## Results on 2026-12-12

| Check | Expected | Observed |
| --- | --- | --- |
| ModelSim 2020.1, tb_ram_tracker | Correct owner at next edge, preserved image, blocked stale Fetch, older data survives | PASS at 160 ns |
| ModelSim 2020.1, tb_fetch | Boot, assembly, stalls, held jump, redirection, early HLT, IRQ fence and wrap assertions | PASS at 6562 ns |
| Short stream 404–423 hex | One packet per edge | 32 consecutive matches |
| Adjacent long instructions 400 and 402 hex | Two edges per packet | Both packets matched including opcode-like W2 |
| 512 cycles with periodic ID hold and data requests | No gaps in consumed addresses, held fields stable | 269 packets checked in order |
| Simulation HEX vs synthesis MIF | Identical 4096 words | All matched |
| Quartus Prime Lite 20.1.1, 5CSEMA5F31C6 | Analyze each unit, infer RAM | Five successful maps. RAM report shows 131072 block memory bits |

The PC map warns about constant upper output bits and unused upper vector inputs. Only bits 11 through 0 address memory. The other four maps had zero warnings. Quartus mapped the single shared logical interface to an AUTO Simple Dual Port memory primitive. Read and write use the same address with mutually exclusive enables. Physical M10K packing, timing and programming file generation require fitting the actual processor.

### Sample observed sequence

After reset release, boot loads 100 hex from F8000100. The first Fetch accepts address 100 at E4. E5 delivers ADD, E6 saves the LDM header and E7 delivers LDM with W2=08000000. E10 admits JMP and suppresses sequential issue. E11 requests 300. HLT enters IF/ID at E13 and blocks refill at E14.

## Connecting the team design

- Follow [tb_fetch](tb_fetch.vhd) for wiring. Connect candidate.valid to Complete and packet_fire to the register enable. Use the selected older recovery for recovery_kill. Keep the predictor independent of fire. Send admitted_next_pc to the IRQ checkpoint only on packet_fire.
- Pass SIM_HEX relative to the simulator working directory and INIT_MIF relative to the Quartus project. Use the assembled program for both. The fixtures in programs test Fetch behavior only.
- Replace the testbench readiness, early halt, prediction, IRQ and MEM stimuli with real peer logic. Joint SWAP, final halt, stack, branch resolution, IRQ service/return and architectural results are unverified.
- Add peer sources and the real processor top to the system project as they become available. Confirm the provisional 20 ns SDC period, clock port and shared types. Run the required 16.1.0.196 flow for delivery. Standalone analysis does not establish full-system timing or resource totals.
