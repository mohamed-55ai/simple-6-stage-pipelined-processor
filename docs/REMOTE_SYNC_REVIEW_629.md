# Remote sync review | 2026-12-18

## Scope

All origin refs were fetched with `git fetch --all --prune`. The comparison below uses committed base `c5bc80bfabb406ff5cc075cd6606fdcec523c350` and the current working files before the final commit. The symbolic `origin/HEAD` points to `origin/main`.

| Remote ref | Tip | Base-only | Remote-only | Review |
|---|---|---:|---:|---|
| `origin/M.REDA` | `f880b88634a6d6475c16bdd228312783b4a4693a` | 26 | 0 | Ancestor of the working branch. |
| `origin/mergefiles` | `d25d527863da610e9efbc1f4c1c6a3366310bf9e` | 29 | 0 | Ancestor of the working branch. |
| `origin/optimization/area-655-alms` | `c5bc80bfabb406ff5cc075cd6606fdcec523c350` | 0 | 0 | Same committed base as the working branch. |
| `origin/main` | `e80ebdde33f5570a6a6da447b2c68530fe5db73c` | 26 | 4 | Contains older I/O paths and merge commits. The active QSF uses the newer RTL/io files. |
| `origin/ereny` | `272d6825ccf12fcf35fa86bcd17d31808e54a88a` | 34 | 2 | The 629 reference RTL was imported from its nested snapshot. The 624 trial and scratch trees were excluded. |
| `origin/member3` | `62ecb2b1ae3b8199c6a5e9e708b6afe235314350` | 2 | 11 | Includes older merges and a stack assertion plus SWAP tests. Shared verification files conflict in a three-way preview. |
| `origin/optimization/area-reduction` | `0615014429341cad80287d1fd3b39508a5bdd614` | 2 | 1 | Adds a simulation-only stack assertion and an older SWAP bench. Shared verification files conflict in a three-way preview. |

## Irene reference and integration

The fetched `origin/ereny` tip was authored by Ereny Emad. Its root is a partial project. All 25 RTL files in `build/area/fit25f_validonly/source/RTL` match the working RTL after line-ending normalization. The reference uses reforwarding for SWAP phase 1. The separate reuse trial fitted at 622 ALMs with Quartus 20.1.1 and was rejected against the 620-ALM parent. The historical 629-ALM result used Quartus 25.1. See [the SWAP report](SWAP_OPERAND_REUSE_629.md).

The remote also tracks 1,227 paths under `build/` and `.area-swap-candidate/`. Those artifacts and the remote branch history remain outside the final commit. The remote `docs/PIPELINE_SWAP_CHANGELOG.md` was reviewed and its relevant findings are recorded in the SWAP report.

## Other differences

`origin/main` includes the I/O interface files at `RTL/execute/input_interface` and `RTL/memory/output_interface.vhd`. The active project uses `RTL/io/input_interface.vhd` and `RTL/io/output_interface.vhd`, whose implementations differ. Importing the older paths would introduce duplicate entity definitions.

`origin/member3` and `origin/optimization/area-reduction` include a simulation-only stack-step assertion absent from the working RTL. Their `tb/tb_swap_area.vhd` uses the former EX1 temporary-register ports and needs adaptation. The working tree already has a separate 112-scenario SWAP bench. The member3 interrupt controller differs in state encoding and saved-context storage. Its QSF and documentation also differ.

Normalized three-way previews for both divergent optimization refs found conflicts in `sim/run_all_available.do` and `verification/measure_area.py`. No merge, cherry-pick or force update was performed. The stack assertion and older SWAP bench remain available for a separate reviewed integration.

## Remote-only commits

These lists use the committed base above. A matching file snapshot can be present in the working tree even when its source commit is outside the branch ancestry.

### `origin/main`

```text
e80ebdd Merge pull request #5 from mohamed-55ai/M.REDA
a74ec60 Merge pull request #4 from mohamed-55ai/ereny
6bbcc5d Merge pull request #3 from mohamed-55ai/mergefiles
8b148d4 add i/o interface
```

### `origin/ereny`

```text
272d682 reduce and solve problems
8b148d4 add i/o interface
```

### `origin/member3`

```text
62ecb2b Merge optimization/area-reduction into member3
385bca2 Merge optimization/area-655-alms into member3
0615014 Guard stack pointer updates and require stack and SWAP regression coverage
0374e58 ..
109f24f ...
612ad28 Merge branch 'optimization/area-reduction' into member3
a6027b9 Merge branch 'optimization/area-reduction' into member3
e80ebdd Merge pull request #5 from mohamed-55ai/M.REDA
a74ec60 Merge pull request #4 from mohamed-55ai/ereny
6bbcc5d Merge pull request #3 from mohamed-55ai/mergefiles
8b148d4 add i/o interface
```

### `origin/optimization/area-reduction`

```text
0615014 Guard stack pointer updates and require stack and SWAP regression coverage
```

## Verification

The final working-tree fit was repeated in `final_629_verify_02` with Quartus 20.1.1 and `--jobs 0` settings. It produced 620 ALMs, 717 registers, 3 DSPs, 16 M10Ks, 131,072 RAM bits, 3.601 ns setup and 0.124 ns hold slack. All 132 performance cases matched the parent. The run passed 8 Python tests and all 19 ModelSim markers.
