import unittest

from assembler.assembler import assemble


class CourseAssembler(unittest.TestCase):
    def test_bare_vectors_select_hex_for_entire_file(self):
        result = assemble(
            "\ufeff.ORG 0 # reset\n\n200\n.ORG 1\n0C00\n.ORG 200\n"
            "LDM R3, FFFC\nSTD R3, 50(R0)\nSHL R3, 0F\nJZ 100\nHLT"
        )
        self.assertTrue(result.ok, result.errors)
        self.assertEqual(result.image[:2], [0x200, 0xC00])
        self.assertEqual(result.image[0x201:0x209:2], [0xFFFC, 0x50, 15, 0x100])
        self.assertEqual(result.image[0x100], 0)

    def test_existing_decimal_syntax_and_strict_targets(self):
        result = assemble(".ORG 0\n.WORD 200\n.ORG 200\nLDM R1, 10\nHLT")
        self.assertTrue(result.ok, result.errors)
        self.assertEqual((result.image[0], result.image[201]), (200, 10))
        self.assertFalse(assemble("JZ 100").ok)

    def test_hex_like_label_has_priority(self):
        result = assemble(".ORG 0\n200\n.ORG 200\nJMP face\nface: HLT")
        self.assertTrue(result.ok, result.errors)
        self.assertEqual(result.image[0x201], 0x202)

    def test_no_jump_into_data_or_second_word(self):
        for target in ("201", "202", "0", "1000"):
            with self.subTest(target=target):
                source = ".ORG 0\n200\n.ORG 200\nJZ " + target + "\n.WORD 0"
                self.assertFalse(assemble(source).ok)
