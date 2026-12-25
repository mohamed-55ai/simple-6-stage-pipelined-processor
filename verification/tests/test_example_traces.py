"""Compare the five saved ModelSim traces with the ISA model."""
from pathlib import Path
import re
import unittest

from assembler.assembler import assemble
from verification.reference_model import Machine

ROOT = Path(__file__).resolve().parents[2]
INPUTS = {
    "Branch": [0x30, 0x50, 0x100, 0x300, 0xFFFF, 0xFFFF, 0x400],
    "BranchPrediction": [],
    "Memory": [0x10FE19, 0x21FFFF, 0xE5F320, 0x600],
    "OneOperand": [0xE, 0x10],
    "TwoOperand": [6, 0x20],
}


class ExampleTraces(unittest.TestCase):
    def test_architectural_results(self):
        log = (ROOT / "docs/reports/modelsim.txt").read_text(encoding="utf-8")
        sections = {s.splitlines()[0]: s for s in log.strip().split("\n\n")}
        for name, inputs in INPUTS.items():
            with self.subTest(program=name):
                source = ROOT / "programs/examples" / (name + ".asm")
                result = assemble(source.read_text(encoding="utf-8-sig"))
                self.assertTrue(result.ok, result.errors)
                cpu = Machine.from_image(result.image, result.image[0], inputs=inputs)
                outputs = []
                for _ in range(10000):
                    event = cpu.step()
                    if event is None:
                        break
                    if event["opcode"] == "OUT":
                        outputs.append(cpu.out)
                self.assertTrue(cpu.halted)
                trace = sections[name]
                regs = [0] * 8
                for index, value in re.findall(r"REG (\d) ([0-9A-F]+)", trace):
                    regs[int(index)] = int(value, 16)
                self.assertEqual(cpu.regs, regs)
                self.assertEqual(outputs, [int(v, 16) for v in re.findall(r"OUTPUT ([0-9A-F]+)", trace)])
                done = re.search(r"DONE \d+ IN (\d+) SP ([0-9A-F]+) F ([0-9A-F]+)", trace)
                self.assertIsNotNone(done)
                self.assertEqual((cpu.input_index, cpu.sp, cpu.ccr),
                                 (int(done[1]), int(done[2], 16), int(done[3], 16)))
