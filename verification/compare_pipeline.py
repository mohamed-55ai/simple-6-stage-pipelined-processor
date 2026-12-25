"""Compare a processor RTL tree against a saved area snapshot using ModelSim."""
import argparse
import re
import sys
import tempfile
from pathlib import Path

from measure_area import ROOT, label, run


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=label)
    parser.add_argument("--candidate", type=label, help="Default is the working tree")
    args = parser.parse_args()
    area = ROOT / "build/area"
    target = area / args.candidate if args.candidate else ROOT
    area.parent.mkdir(parents=True, exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix="pipeline_compare_", dir=area.parent))
    print(folder, flush=True)
    run(folder, folder / "assembler.log", sys.executable, str(ROOT / "assembler/assembler.py"),
        str(ROOT / "verification/pipeline_stress.asm"), "-o", "stress.hex")
    commands = ["onerror {quit -code 1}", "onbreak {quit -code 1}", "set BreakOnAssertion 2"]
    for lib, source in [("reference", area / args.reference), ("work", target)]:
        qsf = source / "quartus/processor.qsf"
        paths = [(qsf.parent / line.split()[-1]).resolve().as_posix()
                 for line in qsf.read_text().splitlines()
                 if line.startswith("set_global_assignment -name VHDL_FILE ")]
        commands.extend([f"vlib {lib}", f"vcom -93 -work {lib} " +
                         " ".join("{" + path + "}" for path in paths)])
    bench = (ROOT / "verification/tb_pipeline_compare.vhd").as_posix()
    commands.extend(["vcom -2008 -work work {" + bench + "}", "vsim work.tb_pipeline_compare",
                     "run -all", "quit -code 0"])
    (folder / "compare.do").write_text("\n".join(commands) + "\n")
    log = run(folder, folder / "compare.log", "vsim", "-c", "-do", "do compare.do")
    if "PASS pipeline comparison" not in log:
        raise SystemExit("Incomplete pipeline comparison")
    rows = re.findall(r"PERF stress\.hex (cycles=[^\r\n]+)\s+#.*?Instance: /tb_pipeline_compare/(original|candidate)", log)
    original = [row for row, name in rows if name == "original"]
    candidate = [row for row, name in rows if name == "candidate"]
    if len(original) < 161 or original != candidate:
        raise SystemExit("Stress program counters are missing or differ")
    print(next(line for line in log.splitlines() if "PASS pipeline comparison" in line))


if __name__ == "__main__":
    main()
