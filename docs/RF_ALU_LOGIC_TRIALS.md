# Register file and ALU area trials | 18 December 2026

## Decision

Keep **pairs** at 751 ALMs. This saves 45 ALMs (5.65%) from the 796-ALM starting point. The gap to 550 is 201 ALMs. The 50 MHz constraint and program cycle counts are unchanged.

The [shifter](../RTL/execution/alu.vhd) uses five combinational stages. Each stage shifts left, shifts right or passes the word through. Guard bits capture carry. A count of 32 selects the original end bit for carry. Larger counts clear carry and data. The [register file](../RTL/decode/register_file.vhd) uses four pairs per port. Only the addressed word contributes to the OR. Keeping pair outputs separate allowed better packing in the measured full design. Reset, R0, write bypass and EX1 forwarding semantics are unchanged.

## Full fits

Local branch optimization/no-dsp-mlab-550 at 7262456128ea5ac859b2ac94c0c09209911f931a with the uncommitted logic-only changes documented in [the previous round](LOGIC_ONLY_AREA.md). Python 3.13.7, ModelSim Starter 2020.1 and Quartus Prime Lite 20.1.1 Build 720. All runs used Cyclone V 5CSEMA5F31C6, integration.mif, AREA, default seed and parallelism, and 20 ns CLK. Each row has 901 registers, zero DSPs, zero MLAB bits, 16 M10Ks and 131072 block RAM bits. Delta is relative to the named parent.

| Trial | Parent | Change | ALMs | Delta | Setup ns | Hold ns |
|---|---|---|---:|---:|---:|---:|
| ref796 | - | Fresh one-hot baseline | 796 | +0 | 5.034 | 0.132 |
| rf332 | ref796 | Group reads into 3, 3 and 2 words | 798 | +2 | 6.066 | 0.121 |
| bidir | ref796 | Bidirectional binary shifter | 781 | -15 | 5.008 | 0.123 |
| adder4 | ref796 | Split logic between adder inputs | 833 | +37 | 4.772 | 0.128 |
| chain | bidir | Cascade adder and shifter | 788 | +7 | 3.892 | 0.126 |
| radix3 | rf332 | Base-three shifter with grouped reads | 778 | -20 | 6.060 | 0.127 |
| share | rf332 | Reuse forwarded B for ALU input | 795 | -3 | 6.144 | 0.122 |
| rfkeep | bidir | Preserve three partial read words | 764 | -17 | 4.693 | 0.125 |
| pairs | bidir | Preserve four two-word read groups | 751 | -30 | 6.246 | 0.124 |
| merge | bidir | Combine register and forwarding selection | 790 | +9 | 4.127 | 0.121 |
| ternary | ref796 | Base-three shifter with original reads | 791 | -5 | 5.165 | 0.125 |
| joint | bidir | Group reads into 3, 3 and 2 words | 772 | -9 | 6.358 | 0.133 |
| stages | pairs | Preserve individual shifter stages | 778 | +27 | 5.166 | 0.135 |
| pairradix | pairs | Use base-three shifter | 761 | +10 | 5.570 | 0.129 |
| pairshare | pairs | Reuse forwarded B for ALU input | 762 | +11 | 6.228 | 0.122 |

The [selected fitter report](../build/area/pairs/build/processor/processor.fit.rpt) attributes 164.5 direct ALMs to the register file and 147.8 to the ALU. In the reference these estimates were 189.8 and 148.9. Packing also changed outside those units. The full fit determines the savings. All 16 M10Ks implement the shared 4096 × 32 RAM.

The selected fit uses 1227 combinational ALUTs. Even pairing every two into one ALM would require 614 ALMs for this mapping alone. A 550-ALM result requires a different logic mapping. This observation does not establish a lower bound for other designs. A broader redesign would need to remove logic from the pipeline and memory control as well as the execution datapath. Individual alternatives above do not establish that 550 is attainable.

## Regression and local reproduction

All 15 completed fits passed 8 Python tests and 21 ModelSim markers across 12 top-level benches. Coverage includes 2048 register cases, 6720 ALU vectors, direct shift boundaries, 110592 forwarding cases, SWAP, reset and IRQ injection. Every one of 132 program runs matched both ref796 and the initial base01 counters individually. Totals remain 16118 cycles, 7263 stalls, 7003 hazards, 2265 holds and 1020 flushes. An initial radix experiment failed VHDL-93 compilation on a non-static case slice. Its corrected version uses a fixed-width digit in radix3.

Use a fresh run name from this worktree. The comparison needs the local ref796 log. The command without --compare reproduces the fit independently.

~~~powershell
$env:Path = "D:/quartus/quartus/bin64;D:/quartus/modelsim_ase/win32aloem;" + $env:Path
python verification/measure_area.py repeat_pairs --jobs 0 --compare ref796
~~~

The selected source hashes and test inputs match the measured copy. See [simulation](../build/area/pairs/simulation.log), [timing](../build/area/pairs/build/processor/processor.sta.summary) and [build log](../build/area/pairs/quartus.log). Quartus reported zero errors and 18 warnings, including 67 pins without exact locations. External I/O timing, board operation and the course version Lite 16.1 remain unverified.
