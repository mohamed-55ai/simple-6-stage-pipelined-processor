# SWAP temporary reuse trial

## Candidate

Parent source: `origin/optimization/area-655-alms` at `e8d0364cbca479547b503522fdee5ef45fc2cb26`.

The candidate removes the 32-bit `swap_temp` storage and its `temp_valid` state from EX1. On the edge that SWAP phase 0 fires in EX1 and phase 1 enters ID/EX1, the processor writes EX1's forwarded-A value into the existing ID/EX1 `read_data1` field. EX1 phase 1 reads that field as ALU-A. If phase 1 stalls in EX1, the ID/EX1 hold preserves the value. Reset or flush invalidates the relevant entry; stale payload bits cannot commit without valid state.

The value captured is `ex1_forwarded_a`, not the raw register-file output. This preserves phase-0 forwarding, including a value that becomes ready after a stall. A simulation assertion checks that a valid phase-1 admission coincides with a firing phase 0. Global hold prevents both from advancing; recovery flushes the entry and resets the SWAP phase. Phase 1 does not need an ordinary read of `read_data1`.

## Pipeline register audit

The parent already invalidates pipeline entries by clearing valid bits without clearing payload buses on flush. ID/EX1 only additionally clears `ctrl.reg_write` on reset as an explicit side-effect reset contract. Removing that one-bit control reset is not justified by the internal-data-only rule. Pipeline payload enables remain necessary: IF/ID, ID/EX1, EX1/EX2, EX2/MEM and MEM/WB can each hold a valid instruction whose fields are still consumed while downstream is stalled. MEM/WB also retains data for forwarding after its one-shot commit.

The supplied Phase 1 table totals 133.2 ALMs, but these are inclusive resource estimates. The source already has the valid-only reset/flush optimization; reducing the table further requires a field-to-consumer and fitted-logic check, not just deleting record fields. Unused `pc` copies are unconsumed in the integrated datapath and are expected to be optimized away by synthesis.

## Result status

The prior implementation's SWAP temporary is estimated at 10.1 ALMs. Reusing ID/EX1 `read_data1` removes that separate state; the added input selection on the existing 32-bit field may consume some or all of the saving. The net ALM change is **not measured**. In addition, the candidate removes reset/kill/valid/IO gating from the internal 32-bit IN sample output; only `sample_done` selects the stable sample or live input. The producer valid bit and all downstream controls still gate architectural effects. This second change may reduce the data gating logic, but its area is also unmeasured.

This environment could not run Python (the available command is a nonfunctional Windows Store alias), ModelSim failed to launch with `Illegal System DLL Relocation`, and Quartus is not installed in the checked locations. The candidate must not be accepted as an area win until the existing processor regression, exact per-case comparison, and full Quartus fit run against the parent.

EX1 also bypasses `alu_control` and connects `alu_op` directly to the ALU. The intermediate block is identity for codes 0 through A and maps B through F to NOP. The ALU itself returns the same zero/NOP result for B through F, so this removes a redundant decode layer without changing those results.

The integration program already executes `SWAP R3, R5` after a POP, and the processor bench checks final values for both registers across 132 interrupt/reset cases. Those are relevant regression checks, but they were not runnable in this environment.
