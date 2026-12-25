"""Generate a ModelSim macro from a project-relative assembly source."""
import hashlib
import argparse
import importlib.util
from pathlib import Path
import re
import sys


def main():
    parser = argparse.ArgumentParser(description="Generate a ModelSim run.do from ASM")
    parser.add_argument("source", nargs="?")
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--output", type=Path, help="Output folder for run.do and supporting files")
    args = parser.parse_args()
    root = args.project.resolve()
    filename = args.source if args.source else input("ASM file path or name: ")
    source = Path(filename.strip().strip('"'))
    if not source.is_absolute():
        source = root / source
    if not source.is_file():
        raise ValueError("ASM file not found: " + str(source))
    spec = importlib.util.spec_from_file_location("sim_assembler", root / "assembler/assembler.py")
    asm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(asm)
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    result = asm.assemble(source.read_text(encoding="utf-8-sig"))
    if not result.ok:
        raise ValueError("\n".join(f"Line {n}: {msg}" for n, msg in result.errors))
    name = source.stem.lower()
    profiles = {
        "test": "9 30", "test2": "", "test3": "",
        "twooperand": "6 20", "oneoperand": "E 10",
        "memory": "10FE19 21FFFF E5F320 600",
        "branch": "30 50 100 300 FFFF FFFF 400", "branchprediction": "",
    }
    values = profiles.get(name)
    if values is None:
        values = input("IN values in hexadecimal, separated by spaces (empty if none): ")
    numbers = [int(v, 16) for v in values.split()]
    if any(not 0 <= n <= 0xFFFFFFFF for n in numbers):
        raise ValueError("IN values must fit in 32 bits")
    delays = []
    if name == "test3":
        radix = input("IRQ delays 20,51,83: decimal or hex? [decimal]: ").strip().lower()
        delays = [32, 81, 131] if radix in ("hex", "h", "16") else [20, 51, 83]
    folder = args.output.resolve() if args.output else root / "generated_sim" / re.sub(r"[^A-Za-z0-9_-]", "_", source.stem)
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "program.hex").write_text(result.hex_text())
    (folder / "program.lst").write_text("\n".join(result.listing))
    template_path = root / "monitor_template.vhd"
    if not template_path.is_file():
        template_path = Path(__file__).resolve().parent / "monitor_template.vhd"
    template = template_path.read_text()
    start = template.index("constant inputs:tbl:=")
    end = template.index("\nbegin", start)
    array = ",".join(f'x"{v:08X}"' for v in numbers)
    template = template[:start] + "constant inputs:tbl:=(others=>(" + (
        array + "," if array else ""
    ) + "others=>x\"00000000\"));" + template[end:]
    # Allow longer input sequences and fail instead of silently supplying missing IN data.
    template = template.replace("0 to 7) of word_t", f"0 to {max(len(numbers), 1)}) of word_t")
    template = template.replace("1 to 1000 loop", "1 to 100000 loop")
    template = template.replace("if work.probe.consume_in='1' then n:=n+1;end if;",
        f'if work.probe.consume_in=\'1\' then assert n < {len(numbers)} '
        'report "Missing IN value" severity failure;n:=n+1;end if;')
    template = template.replace("if emit and dout=x\"00000070\" then start:=i;end if;",
        'if emit and dout=x"00000070" and start=-1000 then start:=i;end if;')
    a = template.index("if (idx=2")
    b = template.index("\nif emit then", a)
    template = template[:a] + (
        "if start/=-1000 and (" + " or ".join(f"i-start={n-1}" for n in delays)
        + ') then irq<=\'1\';report "IRQ delay "&integer\'image(i-start+1);end if;'
        if delays else ""
    ) + template[b:]
    template = template.replace('report "TIMEOUT";', 'assert false report "TIMEOUT" severity failure;')
    (folder / "monitor.vhd").write_text(template)
    (folder / "probe.vhd").write_text(
        "library ieee;use ieee.std_logic_1164.all;package probe is "
        "signal consume_in:std_logic;end package;")
    core = (root / "RTL/processor.vhd").read_text()
    point = core.index("begin", core.index("architecture structural")) + 5
    core = core[:point] + "\nwork.probe.consume_in <= ex1_fire and dx.ctrl.io_read;\n" + core[point:]
    (folder / "observed.vhd").write_text(core)
    files = re.findall(r"^set_global_assignment -name VHDL_FILE (.+)$",
                       (root / "quartus/processor.qsf").read_text(), re.M)
    def quote(p):
        s = Path(p).resolve().as_posix()
        if any(c in s for c in "{}\n\r"):
            raise ValueError("Unsupported path characters")
        return "{" + s + "}"
    commands = ["onerror {abort}", "catch {quit -sim}", "cd " + quote(folder),
                "if {![file isdirectory work]} {vlib work}", "vmap work work",
                "vcom -2008 probe.vhd"]
    for f in files:
        p = (root / "quartus" / f.strip().strip('"')).resolve()
        if p.name != "processor.vhd":
            commands.append("vcom -93 " + quote(p))
    commands += ["vcom -2008 observed.vhd monitor.vhd",
                 "vsim -voptargs=+acc -wlf waveform.wlf -gimg=program.hex -gidx=0 work.extra_monitor",
                 "if {![batch_mode]} {", "view wave", "catch {delete wave *}"]
    for sig in "clk rst irq o dout h pc sp flags regs din w".split():
        radix = "hexadecimal" if sig in ("dout", "pc", "sp", "regs", "din") else "binary"
        commands.append(f"add wave -radix {radix} sim:/extra_monitor/{sig}")
    commands += ["}", "log -r sim:/extra_monitor/*", "run -all",
                 "if {![batch_mode]} {wave zoom full}"]
    (folder / "run.do").write_text("\n".join(commands) + "\n")
    assert digest == hashlib.sha256(source.read_bytes()).hexdigest()
    print("Created " + str(folder / "run.do"))
    print("IRQ cycles after OUT 70:", delays)
    print("ModelSim > Tools > Tcl > Execute Macro > select run.do")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print("ERROR:", error)
        sys.exit(1)
