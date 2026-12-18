import unittest

from verification.reference_model import Machine, OP, add32, shift32, sub32


def encode(opcode, f1=0, f2=0, f3=0, low=0):
    return ((opcode & 0x1F) << 27) | ((f1 & 7) << 24) | ((f2 & 7) << 21) | ((f3 & 7) << 18) | (low & 0x3FFFF)


class ArithmeticTests(unittest.TestCase):
    def test_add_wrap_and_carry(self):
        self.assertEqual(add32(0xFFFFFFFF, 1), (0, 1))

    def test_sub_carry_is_unsigned_borrow(self):
        self.assertEqual(sub32(3, 5), (0xFFFFFFFE, 1))

    def test_shift_boundaries(self):
        self.assertEqual(shift32(1, 32, True), (0, 1, True))
        self.assertEqual(shift32(0x80000000, 32, False), (0, 1, True))
        self.assertEqual(shift32(1, 33, True), (0, 0, True))
        self.assertEqual(shift32(0xA5, 0, False), (0xA5, 0, False))


class MachineTests(unittest.TestCase):
    def test_ldm_iadd_and_halt(self):
        image = [0] * 16
        image[0] = encode(OP["LDM"], f1=1)
        image[1] = 10
        image[2] = encode(OP["IADD"], f1=1, f2=1)
        image[3] = 0xFFFFFFFB
        image[4] = encode(OP["HLT"])
        cpu = Machine.from_image(image)
        cpu.run()
        self.assertEqual(cpu.regs[1], 5)

    def test_call_and_return_address(self):
        image = [0] * 0x30
        image[0] = encode(OP["CALL"])
        image[1] = 0x20
        image[2] = encode(OP["HLT"])
        image[0x20] = encode(OP["RET"])
        cpu = Machine.from_image(image)
        cpu.step()
        self.assertEqual(cpu.pc, 0x20)
        self.assertEqual(cpu.memory[0xFFF], 2)
        self.assertEqual(cpu.sp, 0xFFE)
        cpu.step()
        self.assertEqual(cpu.pc, 2)

    def test_taken_branch_clears_only_its_flag(self):
        image = [0] * 8
        image[0] = encode(OP["JZ"])
        image[1] = 4
        cpu = Machine.from_image(image)
        cpu.ccr = 0b111
        cpu.step()
        self.assertEqual(cpu.pc, 4)
        self.assertEqual(cpu.ccr, 0b110)

    def test_int_frame_and_rti_round_trip(self):
        image = [0] * 16
        image[0] = encode(OP["INT"], low=0)
        image[2] = 8
        cpu = Machine.from_image(image)
        cpu.ccr = 0b101
        cpu.step()
        self.assertEqual(cpu.memory[0xFFF], (0x5 << 12) | 1)
        self.assertEqual(cpu.pc, 8)
        # The handler returns using the same frame format.
        cpu.memory[8] = encode(OP["RTI"])
        cpu.step()
        self.assertEqual(cpu.pc, 1)
        self.assertEqual(cpu.ccr, 0b101)
        self.assertEqual(cpu.sp, 0xFFF)


if __name__ == "__main__":
    unittest.main()
