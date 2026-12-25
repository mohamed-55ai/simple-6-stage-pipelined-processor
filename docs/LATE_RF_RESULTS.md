# Late register reads on Cyclone V

The static processor uses **587 ALMs and 653 registers**, down from 637 and 749 at commit 497e99b. The port uses the fit25h_nobypass experiment in ereny commit 272d682. The project keeps the direct W2 shift count, shared stack step, simulation-only stack direction check and valid-qualified MEM writeback.

## Data path

[Decode](../RTL/decode/id_stage.vhd) selects source IDs for hazard detection. In the [processor](../RTL/processor.vhd), ID/EX1 holds those IDs and EX1 reads the two MLAB banks combinationally. EX1 forwarding covers WB collisions, so the integrated register file disables its local bypass. Standalone decode retains the default bypass. The integrated design no longer consumes the two 32-bit ID/EX1 operand data fields.

[SWAP phase 1](../RTL/execution/ex1_stage.vhd) ignores the phase-0 write in EX1/EX2. It selects the original F1 from the youngest older producer or the register file. A simulation monitor checks the adjacent producer and original value when phase 1 fires. Reset and flush cancel the check.

## Controlled fits

Quartus Prime Lite 20.1.1 Build 720, 5CSEMA5F31C6, 20 ns CLK, default seed and parallelism. Every row uses 3 DSPs and 16 M10Ks with 131,072 bits. Slack is the minimum CLK value across reported corners.

| Local run | EX1 B selection | ID/EX1 payload during simultaneous reset or flush and load | ALMs | Registers | Setup ns | Hold ns |
|---|---|---|---:|---:|---:|---:|
| merged637_01 (previous core) | Shared | Load | 637 | 749 | 3.492 | 0.122 |
| late_rf_both_01 | Shared | Load | 588 | 653 | 3.456 | 0.122 |
| late_rf_enable_01 | Direct | Load | 601 | 653 | 2.643 | 0.124 |
| late_rf_shared_01 | Shared | Hold | 594 | 653 | 2.694 | 0.121 |
| late_rf_original_01 (selected) | Direct | Hold | 587 | 653 | 2.537 | 0.122 |

The selected fit reproduces the isolated review_fit25h_nobypass result. Reset and flush invalidate ID/EX1 before load. Reset also clears reg_write. Store data still uses forwarded B. The 50 MHz constraint passed with zero TNS. Setup margin fell by 0.955 ns relative to 637 ALMs. The final build produced a SOF with zero errors and 19 warnings. All 67 pins still lack exact locations, so external I/O timing remains unverified. Course ranking requires a separate Quartus Lite 16.1.0.196 build.

## Verification

The final run passed 8 Python tests and all 21 ModelSim markers. Both register file modes run through 2,048 cases each. Directed tests cover SWAP producer priority, blocked operands, hold and flush, WB collisions, shifts and ID/EX1 control priority.

All 132 named cases matched merged637_01, review_fit25h_nobypass and swap655_final17 individually. Totals were 16,118 cycles, 7,263 stalls, 7,003 hazards, 2,265 holds and 1,020 flushes. The 21 SWAP runs were also compared separately and matched. A separate local 1,297-instruction stress program checked 384 outputs and final register values against the reference model in 1,616 cycles.

Run from the repository root with ModelSim and Quartus Lite on PATH. Use a fresh label. The optional comparison requires the previous local simulation log.

```sh
python verification/measure_area.py late_rf_repeat --jobs 0 --compare merged637_01
```

Omit the comparison flag and label on a clean checkout without the reference log. Local evidence is under build/area/late_rf_original_01 and build/rf_review/late_rf_original_01.
