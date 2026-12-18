"""Sequential architectural reference model for the V8 processor plan.

The model uses word addresses and applies one instruction per ``step``. It is
independent of RTL control encodings apart from the published opcode/field
layout. IRQ sampling is supplied at instruction boundaries by the harness.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from typing import Iterable, Mapping

MASK32 = 0xFFFFFFFF
MASK12 = 0xFFF

OP = {
    "NOP": 0x00, "HLT": 0x01, "SETC": 0x02, "IN": 0x03,
    "OUT": 0x04, "NOT": 0x05, "INC": 0x06, "MOV": 0x07,
    "SWAP": 0x08, "ADD": 0x09, "SUB": 0x0A, "AND": 0x0B,
    "IADD": 0x0C, "CMP": 0x0D, "SHR": 0x0E, "SHL": 0x0F,
    "PUSH": 0x10, "POP": 0x11, "LDM": 0x12, "LDD": 0x13,
    "STD": 0x14, "JZ": 0x15, "JN": 0x16, "JC": 0x17,
    "JMP": 0x18, "CALL": 0x19, "RET": 0x1A, "INT": 0x1B,
    "RTI": 0x1C,
}
LONG_OPS = {OP[n] for n in ("IADD", "SHR", "SHL", "LDM", "LDD", "STD",
                             "JZ", "JN", "JC", "JMP", "CALL")}


def add32(a: int, b: int) -> tuple[int, int]:
    total = (a & MASK32) + (b & MASK32)
    return total & MASK32, (total >> 32) & 1


def sub32(a: int, b: int) -> tuple[int, int]:
    a &= MASK32
    b &= MASK32
    return (a - b) & MASK32, int(a < b)  # Team carry convention: borrow.


def shift32(value: int, count: int, left: bool) -> tuple[int, int, bool]:
    """Return result, shifted-out bit, and whether carry should be written."""
    value &= MASK32
    if count == 0:
        return value, 0, False
    if count < 32:
        if left:
            return (value << count) & MASK32, (value >> (32 - count)) & 1, True
        return value >> count, (value >> (count - 1)) & 1, True
    if count == 32:
        return 0, (value & 1 if left else (value >> 31) & 1), True
    return 0, 0, True


@dataclass
class Machine:
    memory: list[int] = field(default_factory=lambda: [0] * 4096)
    regs: list[int] = field(default_factory=lambda: [0] * 8)
    pc: int = 0
    sp: int = 0xFFF
    # CCR bit positions: Z=0, N=1, C=2; architectural bit 3 is unused.
    ccr: int = 0
    out: int = 0
    halted: bool = False
    inputs: list[int] = field(default_factory=list)
    input_index: int = 0
    writes: list[tuple[int, int]] = field(default_factory=list)

    @classmethod
    def from_image(cls, image: Iterable[int], start_pc: int = 0,
                   inputs: Iterable[int] = ()) -> "Machine":
        mem = [0] * 4096
        for i, word in enumerate(image):
            if i >= len(mem):
                raise ValueError("program image exceeds 4096 words")
            mem[i] = int(word) & MASK32
        return cls(memory=mem, pc=start_pc & MASK12,
                   inputs=[int(x) & MASK32 for x in inputs])

    def _write_reg(self, rd: int, value: int) -> None:
        self.regs[rd] = value & MASK32

    def _flags(self, result: int, carry: int | None = None) -> None:
        result &= MASK32
        self.ccr = (self.ccr & ~0x3) | int(result == 0) | (((result >> 31) & 1) << 1)
        if carry is not None:
            self.ccr = (self.ccr & ~0x4) | ((carry & 1) << 2)
        self.ccr &= 0x7

    def _push_frame(self, return_pc: int) -> None:
        # Shared frame contract: {16'b0, CCR[3:0], return_pc[11:0]}.
        frame = ((self.ccr & 0xF) << 12) | (return_pc & MASK12)
        self.memory[self.sp] = frame & MASK32
        self.writes.append((self.sp, frame & MASK32))
        self.sp = (self.sp - 1) & MASK12

    def take_interrupt(self, vector_address: int = 1,
                       return_pc: int | None = None) -> None:
        """Apply an already-accepted IRQ at the harness-selected boundary."""
        resume = self.pc if return_pc is None else return_pc
        self._push_frame(resume)
        self.pc = self.memory[vector_address & MASK12] & MASK12

    def step(self) -> dict[str, int | str] | None:
        if self.halted:
            return None
        pc = self.pc & MASK12
        w1 = self.memory[pc]
        opcode = (w1 >> 27) & 0x1F
        f1, f2, f3 = (w1 >> 24) & 7, (w1 >> 21) & 7, (w1 >> 18) & 7
        w2 = self.memory[(pc + 1) & MASK12] if opcode in LONG_OPS else 0
        seq_pc = (pc + (2 if opcode in LONG_OPS else 1)) & MASK12
        a, b, c = self.regs[f1], self.regs[f2], self.regs[f3]
        next_pc = seq_pc
        name = next((n for n, code in OP.items() if code == opcode), "RESERVED")

        if name == "HLT":
            self.halted = True
        elif name == "SETC":
            self.ccr |= 0x4
        elif name == "IN":
            if self.input_index >= len(self.inputs):
                raise RuntimeError("IN executed without a recorded input sample")
            self._write_reg(f1, self.inputs[self.input_index])
            self.input_index += 1
        elif name == "OUT":
            self.out = b
        elif name == "NOT":
            result = (~a) & MASK32; self._write_reg(f1, result); self._flags(result)
        elif name == "INC":
            result, carry = add32(a, 1); self._write_reg(f1, result); self._flags(result, carry)
        elif name == "MOV":
            self._write_reg(f1, b)
        elif name == "SWAP":
            # Architectural operation is atomic; the RTL uses two micro-ops.
            self._write_reg(f1, b); self._write_reg(f2, a)
        elif name == "ADD":
            result, carry = add32(b, c); self._write_reg(f1, result); self._flags(result, carry)
        elif name == "SUB":
            result, carry = sub32(b, c); self._write_reg(f1, result); self._flags(result, carry)
        elif name == "AND":
            result = b & c; self._write_reg(f1, result); self._flags(result)
        elif name == "IADD":
            result, carry = add32(b, w2); self._write_reg(f1, result); self._flags(result, carry)
        elif name == "CMP":
            result, carry = sub32(a, b); self._flags(result, carry)
        elif name in ("SHR", "SHL"):
            result, carry, write_c = shift32(a, w2, name == "SHL")
            self._write_reg(f1, result); self._flags(result, carry if write_c else None)
        elif name == "LDM":
            self._write_reg(f1, w2)
        elif name == "LDD":
            address = (b + w2) & MASK12; self._write_reg(f1, self.memory[address])
        elif name == "STD":
            address = (b + w2) & MASK12; self.memory[address] = c & MASK32
            self.writes.append((address, c & MASK32))
        elif name == "JZ":
            taken = (self.ccr & 1) != 0
            if taken: next_pc = w2 & MASK12; self.ccr &= ~1
        elif name == "JN":
            taken = ((self.ccr >> 1) & 1) != 0
            if taken: next_pc = w2 & MASK12; self.ccr &= ~2
        elif name == "JC":
            taken = ((self.ccr >> 2) & 1) != 0
            if taken: next_pc = w2 & MASK12; self.ccr &= ~4
        elif name == "JMP":
            next_pc = w2 & MASK12
        elif name == "CALL":
            self.memory[self.sp] = seq_pc; self.writes.append((self.sp, seq_pc))
            self.sp = (self.sp - 1) & MASK12; next_pc = w2 & MASK12
        elif name in ("PUSH", "POP", "RET"):
            if name == "PUSH":
                self.memory[self.sp] = b; self.writes.append((self.sp, b & MASK32))
                self.sp = (self.sp - 1) & MASK12
            else:
                address = (self.sp + 1) & MASK12
                value = self.memory[address]; self.sp = address
                if name == "POP": self._write_reg(f1, value)
                else: next_pc = value & MASK12
        elif name == "INT":
            # Shared frame contract gives INT return PC=A+1. A distinct sample
            # in verification-plan V41 (000050C9 for A=200/CCR=0101) conflicts
            # with that formula; the documented frame equation and INT return
            # rule are used here until the sample vector is corrected.
            self._push_frame(seq_pc)
            vector_address = 2 + (w1 & 1)
            next_pc = self.memory[vector_address] & MASK12
        elif name == "RTI":
            frame_address = (self.sp + 1) & MASK12
            frame = self.memory[frame_address]
            self.sp = frame_address
            self.ccr = (frame >> 12) & 0x7  # CCR bit 3 remains unused.
            next_pc = frame & MASK12
        # Reserved opcodes act as NOP under the V8 team convention.

        self.pc = next_pc & MASK12
        return {"pc": pc, "opcode": name, "next_pc": self.pc,
                "sp": self.sp, "ccr": self.ccr}

    def run(self, max_steps: int = 100_000) -> list[dict[str, int | str]]:
        trace = []
        for _ in range(max_steps):
            event = self.step()
            if event is None:
                return trace
            trace.append(event)
        raise TimeoutError(f"machine did not halt within {max_steps} instructions")
