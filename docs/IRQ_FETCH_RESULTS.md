# Interrupt and fetch results | 16 December 2026

**748 ALMs and 750 registers** in the selected static processor. This saves 21 ALMs (2.7%) and 36 registers (4.6%) against commit `36a5283`. The 50 MHz clock passed, with less setup margin than the previous build.

## Quartus comparison

The existing baseline matched the checkout by source hash. Five fresh builds used Quartus Prime Lite 20.1.1.720 with default compiler settings on Cyclone V 5CSEMA5F31C6. Each row compares the full processor with its immediate predecessor. All runs used 3 DSPs and 16 M10Ks with 131,072 block memory bits.

| Trial | Change | ALMs | Delta | Registers | Delta | Setup ns | Hold ns |
|---|---|---:|---:|---:|---:|---:|---:|
| 28_forward | Baseline | 769 | 0 | 786 | 0 | 2.775 | 0.123 |
| 30_irq_frontier | Use admission PC during drain | 763 | -6 | 774 | -12 | 3.186 | 0.123 |
| 31_service_pc | Share frame and vector PC | 765 | +2 | 762 | -12 | 3.936 | 0.121 |
| 32_resume_pc | One PC for all interrupt phases | 760 | -5 | 750 | -12 | 3.391 | 0.119 |
| 33_credits | Direct FIFO space check | 766 | +6 | 750 | 0 | 3.126 | 0.124 |
| **34_fifo** | **Two occupancy flags** | **748** | **-18** | **750** | **0** | **1.211** | **0.125** |

### Interrupt controller

Trial 32 saved 9 ALMs and 36 registers against the baseline. Four 12-bit registers became one. While idle and draining, resume_pc tracks the next accepted PC, including predictions and recovery. Software INT captures its sequential return PC. Hardware IRQ retains the drained PC. The address stays stable through a delayed stack push. After the write completes, the vector reply supplies the next PC. Sample saved_return_pc during the frame write, int_load_pc_value on int_load_pc, and drain_resume_pc during drain. These outputs share a register and can change outside their valid phases.

### Fetch unit

Trial 34 saved 12 ALMs against trial 32. The FIFO retains two slots. The buffered flag indicates at least one word and full indicates two. A pop immediately frees a slot. A reply cannot arrive while both slots are already occupied, which is checked by a simulation assertion. The IRQ fence can still request a missing second word. Trial 32 at commit `120cc52` is the higher-margin alternative if timing becomes limiting.

## Verification

All variants passed eight Python tests and the ModelSim regression. The new interrupt test also ran against the baseline and trials 30 and 31 in separate simulations using identical RTL. It exercises delayed writes, delayed reads and responses, recovery during drain and a pending IRQ during software INT. The expanded suite includes 14 benches with 110,592 forwarding combinations, 6,720 ALU vectors and 2,048 register-file cases.

Each of 132 runs matched individually across cycles, stalled edges, hazards, global holds and IF/ID flushes. The set includes integration, 50 IRQ positions, 80 reset positions and logic. Totals were 16,118 cycles, 7,263 stalls, 7,003 hazard cycles, 2,265 global holds and 1,020 flushes. Hazard and hold overlap counts once in stalls.

The existing fetch scoreboard consumed 269 packets in 512 cycles for every variant. A separate deterministic comparison checked trials 33 and 34 against the original fetch unit over 20,000 cycles. Both matched controls every cycle and packet values whenever complete, including 5,144 admissions. The reference drives both memory reply streams.

## Repeat locally

Run from the repository root with the baseline commit available in Git.

```sh
python verification/compare_fetch.py --reference 36a5283
python verification/measure_area.py repeat_irq_fetch --jobs 0
```

Add `--compare 28_forward` to the second command when the original local log exists. Use a fresh run label. Selected reports and the programming file are under `build/area/34_fifo/build/processor/`. Trial logs and performance.json remain local.

Quartus reported zero errors and 19 warnings. All 67 pins still need exact locations and external I/O timing remains incomplete. These results cover the supplied tests and constrained clock paths. Repeat on the required Lite 16.1.0.196 release with the official programs before ranking.
