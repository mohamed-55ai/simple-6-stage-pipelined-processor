.ORG 0
.WORD start, irq_handler, int_zero, int_one
.ORG 4
start: LDM R3, 76
INC R3
OUT R3
LDM R2, 100
STD R3, 5(R2)
LDD R1, 5(R2)
ADD R4, R1, R3
PUSH R4
POP R5
SWAP R3, R5
CMP R3, R4
JZ good
OUT R0
HLT
good: CALL subroutine
SETC
INT 0
JC restored
HLT
restored: INT 1
IN R6
IADD R6, R6, 1
OUT R6
HLT
subroutine: INC R0
RET
int_zero: INC R0
RTI
int_one: INC R0
RTI
irq_handler: INC R7
RTI
