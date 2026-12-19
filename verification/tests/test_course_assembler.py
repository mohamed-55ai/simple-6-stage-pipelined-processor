import unittest

from assembler.assembler import assemble


class CourseAssembler(unittest.TestCase):
    def test_data_without_reset_vector_selects_hex(self):
        result = assemble(".ORG 200\nLDM R1,10\n.ORG 700\nfirst: 2F\n40\n703\n50")
        self.assertTrue(result.ok, result.errors)
        self.assertEqual(result.image[0x201], 0x10)
        self.assertEqual(result.labels["first"], 0x700)
        self.assertEqual(result.image[0x700:0x704], [0x2F, 0x40, 0x703, 0x50])

    def test_bare_data_has_word_protections(self):
        for source in (".ORG 700\n2F\n.ORG 700\n40", ".ORG 700\n2F\nJZ 700",
                       ".ORG 700\n100000000", ".ORG 700\nADD", ".ORG FFF\nFF"):
            with self.subTest(source=source):
                self.assertFalse(assemble(source).ok)
        result = assemble(".ORG FFF\n0xADD", stack_reserve=0)
        self.assertTrue(result.ok, result.errors)
        self.assertEqual(result.image[0xFFF], 0xADD)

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
