"""Run a clean regression and a full Quartus build on the same source snapshot."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
MARKERS = (
    "PASS tb_ram_tracker", "PASS tb_fetch", "tb_ex2_branch completed",
    "tb_predictor completed", "tb_alu_forward completed", "PASS: EX1 IN sample",
    "TB_DECODE_RF: ALL CHECKS PASSED", "TB_WRITEBACK_HALT: ALL CHECKS PASSED",
    "PASS: Option B Member 4", "PASS tb_processor:", "PASS tb_logic_program",
    "PASS tb_alu_equivalence",
)


def run(folder, log, *cmd):
    print(folder.name, cmd[0], flush=True)
    with log.open("w") as output:
        result = subprocess.run(cmd, cwd=folder, stdout=output, stderr=subprocess.STDOUT)
    text = log.read_text(errors="replace")
    if result.returncode or re.search(r"\*\* (Failure|Error|Fatal):", text):
        raise SystemExit(text[-1800:])
    return text


def metrics(folder):
    reports = folder / "build/processor"
    fit = (reports / "processor.fit.summary").read_text()
    sta = (reports / "processor.sta.summary").read_text()
    if "Fitter Status : Successful" not in fit or not (reports / "processor.sof").is_file():
        raise SystemExit("Incomplete fit or programming output")
    def value(label):
        return int(re.search(re.escape(label) + r" : ([\d,]+)", fit)[1].replace(",", ""))
    def slack(kind):
        return min(map(float, re.findall(kind + r" 'CLK'\s+Slack : ([-\d.]+)", sta)))
    return dict(alms=value("Logic utilization (in ALMs)"), registers=value("Total registers"),
                bits=value("Total block memory bits"), blocks=value("Total RAM Blocks"),
                setup=slack("Setup"), hold=slack("Hold"))


def label(value):
    if not re.fullmatch(r"[a-z0-9_-]+", value):
        raise argparse.ArgumentTypeError("Use lowercase letters, digits, underscores or hyphens")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("label", type=label)
    parser.add_argument("--jobs", type=int, default=1,
                        help="Quartus parallel processors. Use 0 for project defaults.")
    args = parser.parse_args()
    if args.jobs < 0:
        parser.error("--jobs cannot be negative")
    folder = ROOT / "build/area" / args.label
    if folder.exists():
        parser.error("Choose a new label to avoid overwriting an existing run")
    snapshot(ROOT, folder)
    measure(folder, args.jobs)


def snapshot(source, folder):
    folder.mkdir(parents=True)
    for name in ("RTL", "tb", "programs", "sim", "assembler", "verification", "quartus"):
        shutil.copytree(source / name, folder / name,
                        ignore=shutil.ignore_patterns("db", "incremental_db", "__pycache__",
                                                      "*.qws", "*.qdf", "*.wlf", "c5_pin_model_dump.txt"))


def measure(folder, jobs):
    qsf = folder / "quartus/processor.qsf"
    if jobs:
        with qsf.open("a") as f:
            f.write(f"\nset_global_assignment -name NUM_PARALLEL_PROCESSORS {jobs}\n")
    sources = sorted((folder / "RTL").rglob("*.vhd")) + [qsf, folder / "quartus/processor.sdc",
                                                         folder / "programs/integration.mif"]
    files = {p.relative_to(folder).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest() for p in sources}
    (folder / "sources.json").write_text(json.dumps(files, indent=2))
    python = run(folder, folder / "python.log", sys.executable, "-m", "unittest",
                 "discover", "-s", "verification/tests")
    if "Ran 0 tests" in python or "OK" not in python:
        raise SystemExit(python)
    sim = run(folder, folder / "simulation.log", "vsim", "-c", "-do", "do sim/run_all_available.do")
    missing = [m for m in MARKERS if m not in sim]
    if missing:
        raise SystemExit(f"Missing results: {missing}")
    print("All test markers found", flush=True)
    run(folder / "quartus", folder / "quartus.log", "quartus_sh", "--flow", "compile", "processor")
    result = metrics(folder)
    print(result, flush=True)
    (folder / "result.json").write_text(json.dumps(result, indent=2))
    if min(result["setup"], result["hold"]) < 0 or result["bits"] != 131072 or result["blocks"] != 16:
        raise SystemExit("Timing or memory check failed")
    return result


if __name__ == "__main__":
    main()
