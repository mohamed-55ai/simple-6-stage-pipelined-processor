# Contributing

## Start a task

Choose an issue or agree on a task with the team. Define the module interface and avoid having two people change the same interface independently.

```sh
git switch main
git pull --ff-only
git switch -c feature/alu
```

Use descriptive branch names such as `feature/alu`, `feature/assembler`, `fix/load-use-stall` or `docs/instruction-format`.

## Commit and submit

```sh
git status
git add RTL/execution/alu.vhd tb/tb_alu_forward.vhd
git commit -m "Implement ALU arithmetic operations"
git push -u origin feature/alu
```

The paths above are examples. Stage only your intended files. Open a pull request to `main` and request review from a teammate. Describe the behavior, validation performed and known limitations. Merge after resolving feedback, then update your local `main`.

## Hardware conventions

- Keep synthesizable hardware in `RTL/` and testbenches in `tb/`.
- Document clock, reset, widths, latency and handshake behavior for each module.
- Define combinational outputs in every path to avoid unintended latches.
- Check forwarding, stalls and flush behavior whenever pipeline control changes.
- Keep required `.qpf`, `.qsf`, `.sdc`, `.do`, `.asm` and memory initialization files in Git.
- Do not commit Quartus databases, compiled simulation libraries, wave dumps or credentials.
- Record tool versions and meaningful simulation/compilation results in the pull request.

Branch review is a team convention until repository rules are explicitly configured. No branch protection is assumed.
