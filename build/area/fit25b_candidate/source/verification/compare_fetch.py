"""Compare fetch with a committed reference in an isolated ModelSim library."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

from measure_area import ROOT, run


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", default="36a5283", help="Baseline git revision")
    args = parser.parse_args()
    source = "RTL/if/fetch_stage.vhd"
    original = subprocess.check_output(
        ["git", "show", "--end-of-options", f"{args.reference}:{source}"], cwd=ROOT, text=True
    )
    # Only the fetch unit is needed from the file that also contains the PC.
    unit = original[original.rindex("library ieee;"):]
    build = ROOT / "build"
    build.mkdir(exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix="compare_fetch_", dir=build))
    print(folder)
    (folder / "orig.vhd").write_text(unit.replace("fetch_unit", "original_fetch"))
    shutil.copyfile(ROOT / "RTL/Common/isa_pkg.vhd", folder / "isa_pkg.vhd")
    shutil.copyfile(ROOT / source, folder / "fetch_stage.vhd")
    shutil.copyfile(ROOT / "verification/tb_compare_fetch.vhd", folder / "compare.vhd")
    (folder / "compare.do").write_text("""onerror {quit -code 1}
onbreak {quit -code 1}
set BreakOnAssertion 2
vlib work
vcom -93 isa_pkg.vhd orig.vhd fetch_stage.vhd
vcom -2008 compare.vhd
vsim work.tb_compare_fetch
run -all
quit -code 0
""")
    log = run(folder, folder / "compare.log", "vsim", "-c", "-do", "do compare.do")
    if "PASS fetch comparison" not in log:
        raise SystemExit("Fetch comparison did not complete")
    print(next(line for line in log.splitlines() if "PASS fetch comparison" in line))


if __name__ == "__main__":
    main()
