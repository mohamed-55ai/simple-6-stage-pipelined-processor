.ORG 0
.WORD start, handler, handler, handler
.ORG 4
start: LDM R1, 11
LDM R2, 22
LDM R3, 33
SWAP R1, R2
SWAP R2, R3
SWAP R1, R1
OUT R3
; Allow the last IRQ to synchronize and drain before HLT enters the pipeline.
NOP
NOP
NOP
NOP
NOP
NOP
NOP
NOP
NOP
NOP
HLT
handler: INC R7
RTI
