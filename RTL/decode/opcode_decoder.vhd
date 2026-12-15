library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Combinational control decode.  Implements support/CONTROL_TABLE.md.
-- valid=0 -> all-zero (bubble-safe) controls regardless of stale opcode.
-- Reserved 0x1D..0x1F behave exactly like NOP (Is_Reserved only flags them).
entity opcode_decoder is
    port (
        opcode            : in  opcode_t;
        valid             : in  std_logic;       -- IF/ID.Valid
        swap_phase        : in  std_logic;       -- from swap_controller

        -- Memory / stack
        Mem_Addr_Sel      : out std_logic;
        Mem_WData_Sel     : out std_logic;
        SP_WE             : out std_logic;
        SP_Update_Sel     : out sp_update_t;
        SP_Addr_Sel       : out std_logic;
        Is_MEM_Read       : out std_logic;
        Is_MEM_Write      : out std_logic;

        -- Control transfer / special
        Is_INT            : out std_logic;
        Branch_Type       : out branch_type_t;
        Is_Uncond         : out std_logic;       -- JMP, CALL
        Is_RTI            : out std_logic;
        Is_RET_RTI        : out std_logic;
        Is_HLT            : out std_logic;

        -- ALU / flags
        ALU_Src2          : out std_logic;
        ALU_Op            : out alu_op_t;
        En_Z              : out std_logic;
        En_N              : out std_logic;
        En_C              : out std_logic;
        Is_Shift          : out std_logic;
        Is_Swap           : out std_logic;

        -- I/O / writeback
        IO_Read           : out std_logic;
        IO_Write          : out std_logic;
        RegWrite          : out std_logic;
        MemtoReg          : out std_logic;

        -- Operand usage
        Is_Use_Rs         : out std_logic;       -- read port A is a real source
        Is_Use_Rt         : out std_logic;       -- read port B is a real source
        Use_Rdst_As_Src1  : out std_logic;       -- A select: 0=F2, 1=F1
        B_Select          : out b_sel_t;         -- B select: 0=F2, 1=F3

        Is_Reserved       : out std_logic
    );
end entity opcode_decoder;

architecture rtl of opcode_decoder is
begin
    decode : process (opcode, valid, swap_phase)
    begin
        -- Safe defaults (== NOP row)
        Mem_Addr_Sel     <= MEM_ADDR_LS;
        Mem_WData_Sel    <= MEM_WDATA_ST;
        SP_WE            <= '0';
        SP_Update_Sel    <= SP_UPD_HOLD;
        SP_Addr_Sel      <= SP_ADDR_SP;
        Is_MEM_Read      <= '0';
        Is_MEM_Write     <= '0';
        Is_INT           <= '0';
        Branch_Type      <= BR_NONE;
        Is_Uncond        <= '0';
        Is_RTI           <= '0';
        Is_RET_RTI       <= '0';
        Is_HLT           <= '0';
        ALU_Src2         <= ALU_SRC2_FWD_B;
        ALU_Op           <= ALU_NOP;
        En_Z             <= '0';
        En_N             <= '0';
        En_C             <= '0';
        Is_Shift         <= '0';
        Is_Swap          <= '0';
        IO_Read          <= '0';
        IO_Write         <= '0';
        RegWrite         <= '0';
        MemtoReg         <= WB_SELECT_ALU;
        Is_Use_Rs        <= '0';
        Is_Use_Rt        <= '0';
        Use_Rdst_As_Src1 <= A_SEL_F2;
        B_Select         <= B_SEL_F2;
        Is_Reserved      <= '0';

        if valid = '1' then
            if not is_legal_opcode(opcode) then
                Is_Reserved <= '1';
            end if;

            case opcode is
                when OP_NOP => null;

                when OP_HLT =>
                    Is_HLT <= '1';

                when OP_SETC =>
                    ALU_Op <= ALU_SETC;
                    En_C   <= '1';

                when OP_IN =>
                    IO_Read  <= '1';
                    RegWrite <= '1';
                    MemtoReg <= WB_SELECT_MEM;

                when OP_OUT =>                       -- source register is F2
                    IO_Write         <= '1';
                    Is_Use_Rt        <= '1';

                when OP_NOT =>
                    ALU_Op           <= ALU_NOT;
                    En_Z <= '1'; En_N <= '1';
                    RegWrite         <= '1';
                    Is_Use_Rs        <= '1';
                    Use_Rdst_As_Src1 <= A_SEL_F1;

                when OP_INC =>
                    ALU_Op           <= ALU_INC;
                    En_Z <= '1'; En_N <= '1'; En_C <= '1';
                    RegWrite         <= '1';
                    Is_Use_Rs        <= '1';
                    Use_Rdst_As_Src1 <= A_SEL_F1;

                when OP_MOV =>                       -- Rd=F1 <- B=F2
                    ALU_Op    <= ALU_PASS_B;
                    RegWrite  <= '1';
                    Is_Use_Rt <= '1';
                    B_Select  <= B_SEL_F2;

                when OP_SWAP =>
                    Is_Swap          <= '1';
                    RegWrite         <= '1';
                    Use_Rdst_As_Src1 <= A_SEL_F1;
                    B_Select         <= B_SEL_F2;
                    if swap_phase = SWAP_PHASE_0 then
                        ALU_Op    <= ALU_PASS_B;     -- Rd=F1 <- R[F2]; Temp <- R[F1]
                        Is_Use_Rs <= '1';
                        Is_Use_Rt <= '1';
                    else
                        ALU_Op    <= ALU_PASS_A;     -- Rd=F2 <- Temp (no fresh RF read)
                        Is_Use_Rs <= '0';
                        Is_Use_Rt <= '0';
                    end if;

                when OP_ADD =>
                    ALU_Op <= ALU_ADD;
                    En_Z <= '1'; En_N <= '1'; En_C <= '1';
                    RegWrite <= '1';
                    Is_Use_Rs <= '1'; Is_Use_Rt <= '1';
                    B_Select <= B_SEL_F3;            -- A = F2, B = F3

                when OP_SUB =>
                    ALU_Op <= ALU_SUB;
                    En_Z <= '1'; En_N <= '1'; En_C <= '1';
                    RegWrite <= '1';
                    Is_Use_Rs <= '1'; Is_Use_Rt <= '1';
                    B_Select <= B_SEL_F3;

                when OP_AND =>
                    ALU_Op <= ALU_AND;
                    En_Z <= '1'; En_N <= '1';
                    RegWrite <= '1';
                    Is_Use_Rs <= '1'; Is_Use_Rt <= '1';
                    B_Select <= B_SEL_F3;

                when OP_IADD =>                      -- Rd=F1 <- R[F2] + W2
                    ALU_Src2  <= ALU_SRC2_W2;
                    ALU_Op    <= ALU_ADD;
                    En_Z <= '1'; En_N <= '1'; En_C <= '1';
                    RegWrite  <= '1';
                    Is_Use_Rs <= '1';

                when OP_CMP =>                       -- A = F1, B = F2, no GPR write
                    ALU_Op           <= ALU_SUB;
                    En_Z <= '1'; En_N <= '1'; En_C <= '1';
                    Is_Use_Rs        <= '1';
                    Is_Use_Rt        <= '1';
                    Use_Rdst_As_Src1 <= A_SEL_F1;
                    B_Select         <= B_SEL_F2;

                when OP_SHR | OP_SHL =>
                    if opcode = OP_SHR then
                        ALU_Op <= ALU_SHR;
                    else
                        ALU_Op <= ALU_SHL;
                    end if;
                    ALU_Src2         <= ALU_SRC2_W2;
                    En_Z <= '1'; En_N <= '1'; En_C <= '1';
                    RegWrite         <= '1';
                    Is_Use_Rs        <= '1';
                    Use_Rdst_As_Src1 <= A_SEL_F1;
                    Is_Shift         <= '1';

                when OP_PUSH =>                      -- source register is F2
                    Mem_Addr_Sel  <= MEM_ADDR_SP;
                    SP_WE         <= '1';
                    SP_Update_Sel <= SP_UPD_DEC;
                    SP_Addr_Sel   <= SP_ADDR_SP;
                    Is_MEM_Write  <= '1';
                    Is_Use_Rt     <= '1';

                when OP_POP =>
                    Mem_Addr_Sel  <= MEM_ADDR_SP;
                    SP_WE         <= '1';
                    SP_Update_Sel <= SP_UPD_INC;
                    SP_Addr_Sel   <= SP_ADDR_SP_INC;
                    RegWrite      <= '1';
                    MemtoReg      <= WB_SELECT_MEM;
                    Is_MEM_Read   <= '1';

                when OP_LDM =>                       -- Rd <- W2, no flags
                    ALU_Src2 <= ALU_SRC2_W2;
                    ALU_Op   <= ALU_PASS_B;
                    RegWrite <= '1';

                when OP_LDD =>                       -- base = F2; EA made in EX2
                    RegWrite    <= '1';
                    MemtoReg    <= WB_SELECT_MEM;
                    Is_Use_Rs   <= '1';
                    Is_MEM_Read <= '1';

                when OP_STD =>                       -- base = F2 (A), data = F3 (B)
                    Is_Use_Rs    <= '1';
                    Is_Use_Rt    <= '1';
                    B_Select     <= B_SEL_F3;
                    Is_MEM_Write <= '1';

                when OP_JZ  => Branch_Type <= BR_JZ;
                when OP_JN  => Branch_Type <= BR_JN;
                when OP_JC  => Branch_Type <= BR_JC;
                when OP_JMP => Is_Uncond   <= '1';

                when OP_CALL =>
                    Is_Uncond     <= '1';
                    Mem_Addr_Sel  <= MEM_ADDR_SP;
                    Mem_WData_Sel <= MEM_WDATA_SEQ_PC;
                    SP_WE         <= '1';
                    SP_Update_Sel <= SP_UPD_DEC;
                    SP_Addr_Sel   <= SP_ADDR_SP;
                    Is_MEM_Write  <= '1';

                when OP_RET =>
                    Mem_Addr_Sel  <= MEM_ADDR_SP;
                    SP_WE         <= '1';
                    SP_Update_Sel <= SP_UPD_INC;
                    SP_Addr_Sel   <= SP_ADDR_SP_INC;
                    Is_RET_RTI    <= '1';
                    Is_MEM_Read   <= '1';

                when OP_INT =>                       -- controller-owned: no pipeline
                    Is_INT <= '1';                   -- read/write/SP controls

                when OP_RTI =>
                    Mem_Addr_Sel  <= MEM_ADDR_SP;
                    Is_RTI        <= '1';
                    SP_WE         <= '1';
                    SP_Update_Sel <= SP_UPD_INC;
                    SP_Addr_Sel   <= SP_ADDR_SP_INC;
                    Is_RET_RTI    <= '1';
                    Is_MEM_Read   <= '1';

                when others => null;                 -- reserved == NOP
            end case;
        end if;
    end process decode;
end architecture rtl;