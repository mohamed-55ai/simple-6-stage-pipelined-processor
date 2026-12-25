.ORG 0
.WORD start, irq, handler, handler
.ORG 4
start: LDM R0, 512
LDM R1, -1
SHL R1, 31
IADD R1, R1, 7
STD R1, 0(R0)
LDD R2, 0(R0)
ADD R2, R2, R1
STD R2, 1(R0)
LDD R3, 1(R0)
SWAP R3, R1
PUSH R3
POP R4
STD R4, 2(R0)
LDD R5, 2(R0)
IN R6
ADD R5, R6, R5
OUT R5
CMP R1, R1
JZ adjacent
adjacent: CALL routine
INT 0
LDD R0, 1(R0)
OUT R0
HLT
routine: INC R5
RET
handler: INC R4
RTI
irq: INC R7
RTI
