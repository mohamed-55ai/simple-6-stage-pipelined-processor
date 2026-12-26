# Pipeline register and SWAP review | 18 December 2026

## Summary

The preserved fitted reference is **629 ALMs and 717 registers** (`fit25f_validonly`). A controlled experiment copied that exact source snapshot, removed two dead `pc` transfers, then changed SWAP phase 1 to reuse the saved forwarded F1 operand in `ID/EX1.read_data1`. The full SWAP candidate fit at **624 ALMs and 715 registers** twice, a repeatable **5-ALM reduction** from the 629-ALM parent. The separate, pre-existing `.area-swap-candidate` folder had previously produced 645 ALMs, but it is a different source snapshot and is not used for this delta.

No tracked RTL was changed in this task. The active `ereny` branch is a partial source tree without a processor top level or Quartus project. The complete `.area-swap-candidate` tree, `swap_area_candidate.patch`, and original area snapshots were already untracked workspace inputs; they were preserved. The earlier incomparable 645-ALM fit artifacts were removed during the requested rollback; the new controlled trial sources and reports are retained under `build/area/`.

## Results and what they mean

| Item | Result | Interpretation |
|---|---:|---|
| Preserved `fit25f_validonly` reference | **629 ALMs**, 717 registers | Successful fit on Cyclone V 5CSEMA5F31C6; Quartus Prime Lite 25.1 |
| Dead-`pc` field removal | 629 ALMs, 717 registers | Tied the reference; synthesis had already removed these unused fields |
| SWAP operand reuse, fit 1 | **624 ALMs**, 715 registers | −5 ALMs versus parent |
| SWAP operand reuse, exact-input repeat | **624 ALMs**, 715 registers | Same result; all 69 measured input files had matching SHA-256 hashes |
| SWAP candidate minimum CLK setup / hold slack | +3.776 ns / +0.120 ns | Positive at every reported corner |
| Reference RAM / DSP | 16 M10Ks, 131,072 bits / 3 DSPs | Same resources recorded by the fit summary |
| Reference minimum CLK setup / hold slack | +3.367 ns / +0.125 ns | Minimum values across the reported timing corners |
| SWAP reuse candidate fit observed during this task | **645 ALMs**, 715 registers | Different source snapshot; do not compare as a controlled +16 ALM delta |
| User's initial pipeline-register inventory | 133.2 ALMs | Historical inventory from a different snapshot; not the fitted total for `fit25f_validonly` |
| Earlier SWAP Temp estimate | 10.1 ALMs | Estimated standalone cost; no isolated parent/candidate fit establishes the net saving |

The preserved reference report is [`processor.fit.summary`](../build/area/fit25f_validonly/source/build/processor/processor.fit.summary); timing is in [`processor.sta.summary`](../build/area/fit25f_validonly/source/build/processor/processor.sta.summary). The full fit completed successfully with zero Quartus errors. Its report lists these pipeline entities:

| Pipeline boundary | Fitted ALMs |
|---|---:|
| IF/ID | 13.5 |
| ID/EX1 | 56.7 |
| EX1/EX2 | 30.8 |
| EX2/MEM | 21.9 |
| MEM/WB | 13.0 |
| **Entity total** | **135.9** |

These values belong to the 629-ALM reference snapshot. Do not substitute the user-provided 133.2 inventory or infer its delta from another source tree.

## Pipeline payload and validity review

The integrated sources already use valid-only reset/flush handling at the pipeline boundaries: reset and flush invalidate the entry without zeroing its data payload. The payload clock enables remain because stalls must retain a live instruction and its fields. ID/EX1 also clears the one-bit `ctrl.reg_write` control on reset; the existing audit retains that explicit control reset. MEM/WB's separate `done` bit still resets and prevents a duplicate commit.

For invalid or flushed entries, downstream issue/fire/commit and side-effect paths are qualified by valid state. That makes clearing all internal payload bits unnecessary. The primary field-lifetime review and current implementation rationale are recorded in the existing [`SWAP_TEMP_REUSE_TRIAL.md`](../.area-swap-candidate/docs/SWAP_TEMP_REUSE_TRIAL.md). Its source tree is separate from the active Git branch.

The earlier MEM-stage optimization is independently documented as **672 → 660 ALMs (-12)** by removing the valid/kill gate from the internal load-data payload while preserving valid-qualified completion and architectural writes. See [`AREA_REDUCTION_676_TO_641.md`](../.area-swap-candidate/docs/AREA_REDUCTION_676_TO_641.md).

## SWAP temporary reuse

The candidate source stores `ex1_forwarded_a`—the already-forwarded F1 value—in the existing `ID/EX1.read_data1` field as phase 1 enters ID/EX1. Phase 1 reads that saved value as ALU-A. The boundary's hold behavior retains it through a stall; reset or flush clears validity so stale payload cannot execute. This removes the separate 32-bit SWAP Temp in that candidate source. It adds selection logic on the existing operand field, so the standalone 10.1-ALM estimate does not predict the net result.

On the controlled 629-ALM source, the reforwarding implementation was replaced by capture of `ex1_forwarded_a` into the existing ID/EX1 field. The selected fitted result is **624 ALMs** (−5), 715 registers (−2), 3 DSPs and 16 M10Ks / 131,072 bits. The minimum reported setup and hold slack are +3.776 ns and +0.120 ns. The same 624-ALM result repeated from byte-identical 69-file inputs.

The retained SWAP RTL is in [`processor.vhd`](../build/area/pipeline_swap_trial/source/RTL/processor.vhd) and [`ex1_stage.vhd`](../build/area/pipeline_swap_trial/source/RTL/execution/ex1_stage.vhd). The successful reports are [`fit 1`](../build/area/pipeline_swap_trial/source/build/processor/processor.fit.summary) and [`repeat`](../build/area/pipeline_swap_repeat/source/build/processor/processor.fit.summary); their 69-file manifests are saved alongside each trial. Both used Quartus Prime Lite 25.1, Cyclone V 5CSEMA5F31C6, the same project QSF and 20 ns SDC, and six auto-detected workers. The separate [`pipeline_pc_trial`](../build/area/pipeline_pc_trial/source/build/processor/processor.fit.summary) demonstrates that deleting the dead ID/EX1 and EX1/EX2 `pc` fields alone has no fitted area effect. The Fitter's direct entity estimates changed from 135.9 ALMs total across the five pipeline boundaries to 126.8 in the SWAP candidate, while the full design improved by 5 ALMs; use the full-device fit for the decision.

The candidate is still an isolated experiment rather than an integrated change on `ereny`: that branch has no processor top or Quartus project. Functional simulation could not run because ModelSim 20.1 exits before startup with `Illegal System DLL Relocation`; the data path is therefore not accepted as functionally verified yet. The older 645-ALM result from the other source tree remains incomparable and was cleaned during rollback.

## Verification and current workspace state

- The 629-ALM reference has a successful Quartus fit and positive setup/hold slack.
- The controlled 624-ALM SWAP candidate fit completed twice with identical results; its parent is the exact 629-source snapshot plus the area-neutral `pc` field cleanup.
- ModelSim could not start, so correctness under SWAP forwarding, stalls and flushes remains unverified by simulation.
- Functional regression for the candidate was not established here: the installed ModelSim failed to launch with a Windows DLL relocation error, and the available Python launcher was inaccessible.
- The active Git branch is `ereny` at `8b148d4`. Tracked RTL has no changes from this task. Existing untracked `.area-swap-candidate/`, `build/`, and `swap_area_candidate.patch` were preserved.

## Decision

The best measured isolated candidate is **624 ALMs**, 5 below the 629-ALM reference. This is a repeatable fit result, not yet a fully verified implementation: run the SWAP forwarding/stall/flush regression before integrating it into a complete branch. The dead-`pc` cleanup by itself saves no ALMs.
