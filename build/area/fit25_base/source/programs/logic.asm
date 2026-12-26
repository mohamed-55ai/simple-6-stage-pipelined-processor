.ORG 0
.WORD start, 0, 0, 0
.ORG 4
start: LDM R1, 5
MOV R2, R1
NOT R2
JN negative
HLT
negative: AND R3, R1, R2
JZ zero
HLT
zero: SUB R4, R3, R1
SHR R4, 1
SHL R4, 1
SETC
SHR R4, 0
JC carried
HLT
carried: NOP
JMP target
STD R2, 4(R0)
target: OUT R4
HLT
