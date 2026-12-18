import unittest
from pathlib import Path

from assembler.assembler import assemble
from verification.reference_model import Machine, OP

PROGRAMS = Path(__file__).resolve().parents[2] / "programs"


class IntegrationImages(unittest.TestCase):
    def test_assembled_images_and_reference_results(self):
        executed = set()
        for name, registers, flags, writes in [
            ("integration", [3, 77, 100, 154, 154, 77, 42, 0], 0,
             [(105, 77), (4095, 154), (4095, 25), (4095, 0x401B), (4095, 31)]),
            ("logic", [0, 5, 0xFFFFFFFA, 0, 0xFFFFFFFA, 0, 0, 0], 2, []),
        ]:
            with self.subTest(program=name):
                result = assemble((PROGRAMS / (name + ".asm")).read_text())
                self.assertTrue(result.ok, result.errors)
                self.assertEqual(result.hex_text(), (PROGRAMS / (name + ".hex")).read_text())
                if name == "integration":
                    self.assertEqual(result.mif_text(), (PROGRAMS / "integration.mif").read_text())
                machine = Machine.from_image(result.image, result.image[0], inputs=[41])
                executed.update(event["opcode"] for event in machine.run(200))
                self.assertEqual(machine.regs, registers)
                self.assertEqual(machine.ccr, flags)
                self.assertEqual(machine.out, registers[6 if name == "integration" else 4])
                self.assertEqual(machine.sp, 4095)
                self.assertEqual(machine.writes, writes)
        self.assertEqual(executed, set(OP))
