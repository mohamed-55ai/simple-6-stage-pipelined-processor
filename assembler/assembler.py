#!/usr/bin/env python3
"""Two-pass assembler for the 6-stage processor (Member 2 deliverable).

Encoding (see docs/CONNECTION_MAP.md):
    W1 = opcode[31:27] | F1[26:24] | F2[23:21] | F3[20:18] | 0 | INT_index[0]
    Registers appear in assembly order as F1, F2, F3.
    Two-word instructions carry the operand / absolute target in W2.

Syntax (decided from the required golden encodings; agree changes with the team):
    comments   ;  #  //            labels   name:
    directives .ORG <addr>   .WORD <v>[, <v>...]
    numbers    decimal (-5) or hex (0x1F);  registers R0..R7
    Course files with a bare vector after .ORG 0..3 use hex throughout.
    In this format conditional branches may target zero-filled gaps (NOP).

Memory image: 4096 words.  M[0..3] are the vector area (reset, IRQ, INT0, INT1)
and accept .WORD or bare course vectors. Code defaults to start at address 4.
The top STACK_RESERVE words (stack grows down from 4095) are rejected.
"""
import argparse
import re
import sys

MEM_WORDS = 4096
VECTOR_WORDS = 4
DEFAULT_CODE_START = 4
DEFAULT_STACK_RESERVE = 16

# narrow = agreed baseline immediate range; wide = full 32-bit (needs team approval)
IMM_NARROW = (-32768, 65535)
IMM_WIDE = (-(2 ** 31), 2 ** 32 - 1)

OPCODES = {
    "NOP": 0x00, "HLT": 0x01, "SETC": 0x02, "IN": 0x03, "OUT": 0x04,
    "NOT": 0x05, "INC": 0x06, "MOV": 0x07, "SWAP": 0x08, "ADD": 0x09,
    "SUB": 0x0A, "AND": 0x0B, "IADD": 0x0C, "CMP": 0x0D, "SHR": 0x0E,
    "SHL": 0x0F, "PUSH": 0x10, "POP": 0x11, "LDM": 0x12, "LDD": 0x13,
    "STD": 0x14, "JZ": 0x15, "JN": 0x16, "JC": 0x17, "JMP": 0x18,
    "CALL": 0x19, "RET": 0x1A, "INT": 0x1B, "RTI": 0x1C,
}

# mnemonic -> (format, words)
FORMATS = {}
for _m in ("NOP", "HLT", "SETC", "RET", "RTI"):
    FORMATS[_m] = ("none", 1)
for _m in ("IN", "NOT", "INC", "POP"):
    FORMATS[_m] = ("r1", 1)
for _m in ("OUT", "PUSH"):
    FORMATS[_m] = ("r_f2", 1)
for _m in ("MOV", "SWAP", "CMP"):
    FORMATS[_m] = ("r2", 1)
for _m in ("ADD", "SUB", "AND"):
    FORMATS[_m] = ("r3", 1)
FORMATS["IADD"] = ("iadd", 2)
FORMATS["SHL"] = ("shift", 2)
FORMATS["SHR"] = ("shift", 2)
FORMATS["LDM"] = ("ldm", 2)
FORMATS["LDD"] = ("mem", 2)
FORMATS["STD"] = ("mem", 2)
for _m in ("JZ", "JN", "JC", "JMP", "CALL"):
    FORMATS[_m] = ("br", 2)
FORMATS["INT"] = ("int", 1)

REG_RE = re.compile(r"^[Rr]([0-9]+)$")
LABEL_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
MEM_RE = re.compile(r"^(.+)\(\s*([^()]+?)\s*\)$")


class Result:
    def __init__(self):
        self.image = [0] * MEM_WORDS
        self.listing = []
        self.errors = []          # list of (line, message)
        self.labels = {}

    @property
    def ok(self):
        return not self.errors

    def hex_text(self):
        return "".join("%08X\n" % w for w in self.image)

    def mif_text(self):
        out = ["DEPTH = %d;" % MEM_WORDS, "WIDTH = 32;",
               "ADDRESS_RADIX = HEX;", "DATA_RADIX = HEX;", "CONTENT BEGIN"]
        out += ["  %03X : %08X;" % (a, w) for a, w in enumerate(self.image)]
        out.append("END;")
        return "\n".join(out) + "\n"


class _Stmt:
    def __init__(self, line, addr, mnem, ops, text):
        self.line, self.addr, self.mnem, self.ops, self.text = line, addr, mnem, ops, text


def _strip_comment(s):
    for marker in (";", "#", "//"):
        i = s.find(marker)
        if i >= 0:
            s = s[:i]
    return s.strip()


def _split_ops(s):
    """Split on commas that are not inside parentheses."""
    ops, depth, cur = [], 0, ""
    for ch in s:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if ch == "," and depth == 0:
            ops.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip() or ops:
        ops.append(cur.strip())
    return ops


def _bare_vector(text):
    return text.upper() not in OPCODES and bool(re.fullmatch(r"(?:0[xX])?[0-9a-fA-F]+", text))


def _course_format(lines):
    """Detect the vector syntax before parsing any addresses or immediates."""
    vector_origin = False
    for text in lines:
        if not text:
            continue
        if vector_origin and _bare_vector(text):
            return True
        vector_origin = re.fullmatch(r"\.ORG\s+(?:0X)?0*[0-3]", text, re.I)
    return False


def assemble(source, wide=False, stack_reserve=DEFAULT_STACK_RESERVE):
    res = Result()
    if not isinstance(stack_reserve, int) or not 0 <= stack_reserve <= MEM_WORDS - VECTOR_WORDS:
        res.errors.append((0, "stack reserve must be in 0..4092 words"))
        return res
    lo, hi = IMM_WIDE if wide else IMM_NARROW
    stack_start = MEM_WORDS - stack_reserve
    stmts = []
    labels = res.labels

    def err(line, msg):
        res.errors.append((line, msg))

    # ------------------------------ pass 1 ------------------------------
    pc = DEFAULT_CODE_START
    lines = source.lstrip("\ufeff").splitlines()
    statements = [_strip_comment(line) for line in lines]
    course = _course_format(statements)
    for lineno, (raw, text) in enumerate(zip(lines, statements), 1):
        if not text:
            continue
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\s*:(.*)$", text)
        if m:
            name, text = m.group(1), m.group(2).strip()
            if name.upper() in OPCODES or REG_RE.match(name):
                err(lineno, "label '%s' collides with a mnemonic/register name" % name)
            elif name in labels:
                err(lineno, "duplicate label '%s' (first defined at address %d)" % (name, labels[name]))
            else:
                labels[name] = pc
            if not text:
                continue
        parts = text.split(None, 1)
        mnem = parts[0].upper()
        ops = _split_ops(parts[1]) if len(parts) > 1 else []
        if course and pc < VECTOR_WORDS and _bare_vector(text):
            mnem, ops = ".WORD", [text]

        if mnem == ".ORG":
            if len(ops) != 1:
                err(lineno, ".ORG needs exactly one address")
                continue
            try:
                a = _parse_int(ops[0], course)
            except ValueError:
                err(lineno, "bad .ORG address '%s'" % ops[0])
                continue
            if not 0 <= a < MEM_WORDS:
                err(lineno, ".ORG address %d outside 0..%d" % (a, MEM_WORDS - 1))
                continue
            pc = a
            continue
        if mnem == ".WORD":
            if not ops:
                err(lineno, ".WORD needs at least one value")
                continue
            for o in ops:
                stmts.append(_Stmt(lineno, pc, ".WORD", [o], raw.strip()))
                pc += 1
            continue
        if mnem not in OPCODES:
            err(lineno, "unknown mnemonic '%s'" % parts[0])
            continue
        stmts.append(_Stmt(lineno, pc, mnem, ops, raw.strip()))
        pc += FORMATS[mnem][1]

    # ------------------------------ pass 2 ------------------------------
    owner = {}

    def place(st, words):
        ok = True
        for i, w in enumerate(words):
            a = st.addr + i
            if a >= MEM_WORDS:
                err(st.line, "memory overflow: address %d is beyond %d" % (a, MEM_WORDS - 1))
                return
            if a >= stack_start:
                err(st.line, "address %d overlaps the reserved stack region (%d..%d)" % (a, stack_start, MEM_WORDS - 1))
                ok = False
            if st.mnem != ".WORD" and a < VECTOR_WORDS:
                err(st.line, "instruction word at address %d overlaps the vector area M[0..%d]" % (a, VECTOR_WORDS - 1))
                ok = False
            if a in owner:
                err(st.line, "address %d already used by line %d" % (a, owner[a]))
                ok = False
        if not ok:
            return
        for i, w in enumerate(words):
            owner[st.addr + i] = st.line
            res.image[st.addr + i] = w & 0xFFFFFFFF
        txt = "%03X: %08X" % (st.addr, words[0] & 0xFFFFFFFF)
        txt += (" %08X" % (words[1] & 0xFFFFFFFF)) if len(words) > 1 else "         "
        res.listing.append("%s   ; line %d: %s" % (txt, st.line, st.text))

    def reg(tok, st):
        m = REG_RE.match(tok.strip())
        if not m or int(m.group(1)) > 7:
            err(st.line, "invalid register '%s' (expected R0..R7)" % tok)
            return None
        return int(m.group(1))

    def value(tok, st, what, rng=None, allow_label=False):
        tok = tok.strip()
        try:
            v = labels[tok] if allow_label and tok in labels else _parse_int(tok, course)
        except ValueError:
            if allow_label and LABEL_RE.match(tok):
                err(st.line, "undefined label '%s'" % tok)
            else:
                err(st.line, "bad %s '%s'" % (what, tok))
            return None
        a, b = rng if rng else (lo, hi)
        if not a <= v <= b:
            err(st.line, "%s %d out of range (%d..%d)" % (what, v, a, b))
            return None
        return v

    def w1(op, f1=0, f2=0, f3=0, idx=0):
        return (OPCODES[op] << 27) | (f1 << 24) | (f2 << 21) | (f3 << 18) | idx

    def nops(st, n):
        if len(st.ops) != n:
            err(st.line, "%s expects %d operand(s), got %d" % (st.mnem, n, len(st.ops)))
            return False
        return True

    code_targets = {st.addr for st in stmts if st.mnem != ".WORD"}
    # A gap contains NOPs, but explicit data and second words are never code.
    non_code = {st.addr for st in stmts if st.mnem == ".WORD"}
    non_code.update(st.addr + 1 for st in stmts
                    if st.mnem != ".WORD" and FORMATS[st.mnem][1] == 2)
    for st in stmts:
        if st.mnem == ".WORD":
            v = value(st.ops[0], st, ".WORD value", IMM_WIDE, allow_label=True)
            if v is not None:
                place(st, [v & 0xFFFFFFFF])
            continue
        fmt = FORMATS[st.mnem][0]
        words = None
        if fmt == "none":
            if nops(st, 0):
                words = [w1(st.mnem)]
        elif fmt == "r1":
            if nops(st, 1):
                r = reg(st.ops[0], st)
                if r is not None:
                    words = [w1(st.mnem, r)]
        elif fmt == "r_f2":
            if nops(st, 1):
                r = reg(st.ops[0], st)
                if r is not None:
                    words = [w1(st.mnem, f2=r)]
        elif fmt == "r2":
            if nops(st, 2):
                a, b = reg(st.ops[0], st), reg(st.ops[1], st)
                if None not in (a, b):
                    words = [w1(st.mnem, a, b)]
        elif fmt == "r3":
            if nops(st, 3):
                a, b, c = (reg(o, st) for o in st.ops)
                if None not in (a, b, c):
                    words = [w1(st.mnem, a, b, c)]
        elif fmt == "iadd":
            if nops(st, 3):
                a, b = reg(st.ops[0], st), reg(st.ops[1], st)
                v = value(st.ops[2], st, "immediate")
                if None not in (a, b, v):
                    words = [w1(st.mnem, a, b), v & 0xFFFFFFFF]
        elif fmt == "shift":
            if nops(st, 2):
                a = reg(st.ops[0], st)
                v = value(st.ops[1], st, "shift count", (0, hi))
                if None not in (a, v):
                    words = [w1(st.mnem, a), v & 0xFFFFFFFF]
        elif fmt == "ldm":
            if nops(st, 2):
                a = reg(st.ops[0], st)
                v = value(st.ops[1], st, "immediate", allow_label=True)
                if None not in (a, v):
                    words = [w1(st.mnem, a), v & 0xFFFFFFFF]
        elif fmt == "mem":
            if nops(st, 2):
                a = reg(st.ops[0], st)
                mm = MEM_RE.match(st.ops[1])
                if not mm:
                    err(st.line, "%s expects offset(Rn), got '%s'" % (st.mnem, st.ops[1]))
                else:
                    v = value(mm.group(1), st, "offset")
                    b = reg(mm.group(2), st)
                    if None not in (a, b, v):
                        if st.mnem == "STD":
                            words = [w1(st.mnem, 0, b, a), v & 0xFFFFFFFF]
                        else:
                            words = [w1(st.mnem, a, b), v & 0xFFFFFFFF]
        elif fmt == "br":
            if nops(st, 1):
                v = value(st.ops[0], st, "branch target", (VECTOR_WORDS, stack_start - 1), allow_label=True)
                if v is not None:
                    gap_ok = course and st.mnem in ("JZ", "JN", "JC") and v not in non_code
                    if v not in code_targets and not gap_ok:
                        err(st.line, "branch target %d is not the start of an instruction" % v)
                    else:
                        words = [w1(st.mnem), v]
        elif fmt == "int":
            if nops(st, 1):
                v = value(st.ops[0], st, "INT index", (0, 1))
                if v is not None:
                    words = [w1(st.mnem, idx=v)]
        if words is not None:
            place(st, words)

    res.listing.sort()
    res.errors.sort()
    return res


def _parse_int(tok, course=False):
    tok = tok.strip()
    if re.fullmatch(r"[+-]?0[xX][0-9a-fA-F]+", tok):
        return int(tok, 16)
    if course and re.fullmatch(r"[+-]?[0-9a-fA-F]+", tok):
        return int(tok, 16)
    if re.fullmatch(r"[+-]?[0-9]+", tok):
        return int(tok, 10)
    raise ValueError(tok)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("source")
    ap.add_argument("-o", "--out", help="memory image, one 32-bit hex word per line")
    ap.add_argument("-l", "--listing", help="address / W1 / W2 / source listing")
    ap.add_argument("--mif", help="also write a Quartus .mif file")
    ap.add_argument("--wide", action="store_true", help="accept full 32-bit immediates (needs team approval)")
    ap.add_argument("--stack-reserve", type=int, default=DEFAULT_STACK_RESERVE)
    args = ap.parse_args(argv)

    with open(args.source, encoding="utf-8-sig") as f:
        res = assemble(f.read(), wide=args.wide, stack_reserve=args.stack_reserve)
    for line, msg in res.errors:
        print("%s:%d: error: %s" % (args.source, line, msg), file=sys.stderr)
    if not res.ok:
        print("%d error(s); no image written" % len(res.errors), file=sys.stderr)
        return 1
    if args.out:
        with open(args.out, "w") as f:
            f.write(res.hex_text())
    if args.mif:
        with open(args.mif, "w") as f:
            f.write(res.mif_text())
    text = "\n".join(res.listing) + "\n"
    if args.listing:
        with open(args.listing, "w") as f:
            f.write(text)
    else:
        sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
