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
    "tb_predictor completed", "tb_alu_forward completed", "PASS forwarding 110592 cases", "PASS: EX1 IN sample",
    "TB_DECODE_RF: ALL CHECKS PASSED", "TB_WRITEBACK_HALT: ALL CHECKS PASSED",
    "PASS: memory and I/O", "PASS tb_processor:", "PASS tb_logic_program",
    "PASS tb_alu_equivalence", "PASS tb_shift_w2_boundaries",
    "PASS tb_register_file 2048", "PASS late RF 2048", "PASS tb_irq_pc",
    "PASS EX1 operand sharing 7 cases", "PASS pipeline ID/EX1 data enable 6 cases",
    "PASS tb_stack_control_area", "PASS tb_swap_area",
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
    report = (reports / "processor.fit.rpt").read_text(errors="replace")
    def resource(label):
        match = re.search(r"^;\s*" + re.escape(label) + r"\s*;\s*([\d,]+)", report, re.M)
        if not match:
            raise SystemExit(f"Missing fitter resource: {label}")
        return int(match[1].replace(",", ""))
    def slack(kind):
        return min(map(float, re.findall(kind + r" 'CLK'\s+Slack : ([-\d.]+)", sta)))
    return dict(alms=value("Logic utilization (in ALMs)"), registers=value("Total registers"),
                dsp=value("Total DSP Blocks"), bits=value("Total block memory bits"),
                blocks=value("Total RAM Blocks"),
                mlab_bits=resource("Total MLAB memory bits"), m10k=resource("M10K blocks"),
                setup=slack("Setup"), hold=slack("Hold"))


def label(value):
    if not re.fullmatch(r"[a-z0-9_-]+", value):
        raise argparse.ArgumentTypeError("Use lowercase letters, digits, underscores or hyphens")
    return value


def performance(log):
    """Read completed runs from the two processor benches in injection order."""
    cases = re.findall(r"PERF_CASE (\d+)", log)
    rows = re.findall(r"PERF programs/(integration|logic)\.hex cycles=(\d+) stalls=(\d+) "
                      r"hazards=(\d+) holds=(\d+) flushes=(\d+)", log)
    if cases != list(map(str, range(131))) or [row[0] for row in rows] != ["integration"] * 131 + ["logic"]:
        raise SystemExit("Incomplete processor performance log")
    names = ["baseline"] + [f"irq_{i}" for i in range(1, 51)] + [
        f"reset_{i}" for i in range(1, 81)] + ["logic"]
    fields = ("cycles", "stalls", "hazards", "holds", "flushes")
    return {name: dict(zip(fields, map(int, row[1:]))) for name, row in zip(names, rows)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("label", type=label)
    parser.add_argument("--jobs", type=int, default=0,
                        help="Quartus parallel processors. Use 0 for project defaults.")
    parser.add_argument("--compare", type=label, help="Require matching performance for every case")
    args = parser.parse_args()
    if args.jobs < 0:
        parser.error("--jobs cannot be negative")
    folder = ROOT / "build/area" / args.label
    if folder.exists():
        parser.error("Choose a new label to avoid overwriting an existing run")
    snapshot(ROOT, folder)
    measure(folder, args.jobs, args.compare)


def snapshot(source, folder):
    folder.mkdir(parents=True)
    (folder / "docs/reports").mkdir(parents=True)
    shutil.copy2(source / "docs/reports/modelsim.txt", folder / "docs/reports/modelsim.txt")
    for name in ("RTL", "tb", "programs", "sim", "assembler", "verification", "quartus"):
        shutil.copytree(source / name, folder / name,
                        ignore=shutil.ignore_patterns("db", "incremental_db", "__pycache__",
                                                      "*.qws", "*.qdf", "*.wlf", "c5_pin_model_dump.txt"))


def measure(folder, jobs, compare=None):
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
    counts = performance(sim)
    (folder / "performance.json").write_text(json.dumps(counts, indent=2))
    if compare:
        reference = performance((folder.parent / compare / "simulation.log").read_text(errors="replace"))
        for case, actual in counts.items():
            if actual != reference[case]:
                raise SystemExit(f"{case} changed from {reference[case]} to {actual}")
        print(f"Matched all {len(counts)} cases against {compare}", flush=True)
    print("All test markers found", flush=True)
    run(folder / "quartus", folder / "quartus.log", "quartus_sh", "--flow", "compile", "processor")
    result = metrics(folder)
    print(result, flush=True)
    (folder / "result.json").write_text(json.dumps(result, indent=2))
    if min(result["setup"], result["hold"]) < 0 or result["bits"] != 131072 or result["blocks"] != 16:
        raise SystemExit("Timing or memory check failed")
    if result["dsp"] or result["mlab_bits"] or result["m10k"] != 16:
        raise SystemExit("Expected zero DSP, zero MLAB bits and 16 M10K blocks")
    return result


if __name__ == "__main__":
    main()
