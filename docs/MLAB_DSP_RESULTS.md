# Register file and shift datapath | 16 December 2026

The selected static processor uses **784 ALMs and 786 registers**. Relative to the incoming branch at `66ff97f`, this saves 201 ALMs (20.4%) and 236 registers (23.1%). The comparison uses Quartus Prime Lite 20.1.1.720 with project defaults, Cyclone V 5CSEMA5F31C6, a 20 ns clock and the integration MIF.

## Full processor fits

| Local trial | Change | ALMs | Registers | DSP | Setup ns | Hold ns |
|---|---|---:|---:|---:|---:|---:|
| 15_default | Incoming branch with address sharing | 985 | 1022 | 0 | 5.712 | 0.132 |
| 16_prediction_default | Separate EX2/MEM addresses | 971 | 1034 | 0 | 5.847 | 0.122 |
| 19_rf_default | MLAB banks on trial 16 | 861 | 786 | 0 | 5.857 | 0.125 |
| 20_rf_dsp | DSP shifter on trial 19 | 789 | 786 | 3 | 3.959 | 0.121 |
| 21_combined | Restore address sharing on trial 20 | 802 | 774 | 3 | 3.420 | 0.125 |
| 22_partial | Four partial products on trial 20 | 794 | 786 | 4 | 4.808 | 0.119 |
| 24_operand | Select operand B in ID on trial 20 | 822 | 765 | 3 | 3.781 | 0.129 |
| 25_index_retry | Shared five-bit shift index on trial 20 | **784** | **786** | **3** | **2.625** | **0.125** |

Trials 21, 22, 24 and 25 are alternatives. The ranking prioritizes ALMs. Keeping separate effective and return addresses costs 12 registers but saved 13 ALMs in trials 20 and 21. The selected result keeps prediction compression. Trial 23 encountered a Quartus Fitter access violation. A clean retry with identical source hashes completed successfully as trial 25.

## How it works

The two read ports use separate 8 x 32 MLAB banks with a common write. Reset clears eight valid bits. An invalid entry reads as zero. A matching write bypasses RAM on either port, including R0. The inferred memory can return unspecified collision data under `no_rw_check`, so the bypass is essential. The simulator can still display all eight registers. The board wrapper leaves that debug view open.

For shift counts n from 1 to 32 the ALU selects one bit in a 32-bit multiplier. Its index is n minus one for SHL. Complementing the five-bit index gives 32 minus n for SHR. Product bit 31 is carry in both directions. A count of zero passes A through and counts above 32 yield zero. The product is combinational in EX1.

## Verification

The selected build passed eight Python tests and thirteen ModelSim benches including 6,720 ALU cases and 2,048 register-file cases. All 132 program runs matched the incoming branch individually for cycles, stalled cycles, hazards, global holds and IF/ID flushes. Totals were 16,118 cycles, 7,263 stalls and 1,020 flushes. The constrained clock passed 50 MHz, though setup margin decreased. These results cover the supplied tests.

A separate Quartus fit of the register file exported a functional VHDL netlist through quartus_eda. ModelSim ran the same address, bypass, reset and consecutive-write checks on both fitted read ports, omitting the simulation-only debug array. All 2,048 cases passed. This check covers the standalone memory without timing annotation. Physical board behavior has not been tested.

## Reproduction and scope

Run `python verification/measure_area.py repeat --jobs 0` from the repository root. Use a new label for each run. Add `--compare 15_default` when the baseline log is available locally. Trial files are under `build/area/<label>/`. The selected programming file and reports are in `build/area/25_index_retry/build/processor/`. The standalone netlist test log is `build/area/rf_net/gate.log`.

Main memory remains 131,072 bits across 16 M10Ks. The selected build completed with zero errors and 19 warnings, including unassigned locations for all 67 pins. External I/O timing is incomplete. Confirm board constraints before programming. Repeat the static default build and official test programs on the required Lite 16.1.0.196 release before ranking.
