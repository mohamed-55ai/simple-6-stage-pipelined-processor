library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package isa_pkg is

    ----------------------------------------------------------------
    -- 1. ARCHITECTURE CONSTANTS
    ----------------------------------------------------------------
    constant WORD_WIDTH       : positive := 32;
    constant ADDR_WIDTH       : positive := 12;
    constant OPCODE_WIDTH     : positive := 5;
    constant REG_ID_WIDTH     : positive := 3;
    constant CCR_WIDTH        : positive := 4;
    constant ALU_OP_WIDTH     : positive := 4;
    constant NUM_REGISTERS    : positive := 8;
    constant MEMORY_DEPTH     : positive := 4096;
    constant INSTRUCTION_1W   : positive := 1;
    constant INSTRUCTION_2W   : positive := 2;

    ----------------------------------------------------------------
    -- 2. DATA TYPES
    ----------------------------------------------------------------
    subtype word_t        is std_logic_vector(WORD_WIDTH-1 downto 0);
    subtype addr_t        is std_logic_vector(ADDR_WIDTH-1 downto 0);
    subtype opcode_t      is std_logic_vector(OPCODE_WIDTH-1 downto 0);
    subtype reg_id_t      is std_logic_vector(REG_ID_WIDTH-1 downto 0);
    subtype ccr_t         is std_logic_vector(CCR_WIDTH-1 downto 0);
    subtype alu_op_t      is std_logic_vector(ALU_OP_WIDTH-1 downto 0);
    subtype branch_type_t is std_logic_vector(1 downto 0);
    subtype sp_update_t   is std_logic_vector(1 downto 0);
    subtype fwd_sel_t     is std_logic_vector(1 downto 0);
    subtype b_sel_t       is std_logic;                     -- diagram: F2/F3 mux
    subtype rec_src_t     is std_logic_vector(2 downto 0);   -- recovery winner id

    type reg_array_t is array (0 to NUM_REGISTERS-1) of word_t;

    ----------------------------------------------------------------
    -- 3. W1 FIELD POSITIONS
    ----------------------------------------------------------------
    constant OPCODE_MSB : natural := 31;
    constant OPCODE_LSB : natural := 27;
    constant REG_FIELD_26_24_MSB : natural := 26;   -- F1
    constant REG_FIELD_26_24_LSB : natural := 24;
    constant REG_FIELD_23_21_MSB : natural := 23;   -- F2
    constant REG_FIELD_23_21_LSB : natural := 21;
    constant REG_FIELD_20_18_MSB : natural := 20;   -- F3
    constant REG_FIELD_20_18_LSB : natural := 18;
    constant RESERVED_MSB : natural := 17;
    constant RESERVED_LSB : natural := 1;
    constant INT_INDEX_BIT : natural := 0;

    ----------------------------------------------------------------
    -- 4. OPCODE DEFINITIONS
    ----------------------------------------------------------------
    constant OP_NOP  : opcode_t := "00000"; -- 0x00
    constant OP_HLT  : opcode_t := "00001"; -- 0x01
    constant OP_SETC : opcode_t := "00010"; -- 0x02
    constant OP_IN   : opcode_t := "00011"; -- 0x03
    constant OP_OUT  : opcode_t := "00100"; -- 0x04
    constant OP_NOT  : opcode_t := "00101"; -- 0x05
    constant OP_INC  : opcode_t := "00110"; -- 0x06
    constant OP_MOV  : opcode_t := "00111"; -- 0x07
    constant OP_SWAP : opcode_t := "01000"; -- 0x08
    constant OP_ADD  : opcode_t := "01001"; -- 0x09
    constant OP_SUB  : opcode_t := "01010"; -- 0x0A
    constant OP_AND  : opcode_t := "01011"; -- 0x0B
    constant OP_IADD : opcode_t := "01100"; -- 0x0C
    constant OP_CMP  : opcode_t := "01101"; -- 0x0D
    constant OP_SHR  : opcode_t := "01110"; -- 0x0E
    constant OP_SHL  : opcode_t := "01111"; -- 0x0F
    constant OP_PUSH : opcode_t := "10000"; -- 0x10
    constant OP_POP  : opcode_t := "10001"; -- 0x11
    constant OP_LDM  : opcode_t := "10010"; -- 0x12
    constant OP_LDD  : opcode_t := "10011"; -- 0x13
    constant OP_STD  : opcode_t := "10100"; -- 0x14
    constant OP_JZ   : opcode_t := "10101"; -- 0x15
    constant OP_JN   : opcode_t := "10110"; -- 0x16
    constant OP_JC   : opcode_t := "10111"; -- 0x17
    constant OP_JMP  : opcode_t := "11000"; -- 0x18
    constant OP_CALL : opcode_t := "11001"; -- 0x19
    constant OP_RET  : opcode_t := "11010"; -- 0x1A
    constant OP_INT  : opcode_t := "11011"; -- 0x1B
    constant OP_RTI  : opcode_t := "11100"; -- 0x1C
    -- Reserved 0x1D..0x1F : treated as NOP (all-safe controls)
    constant OP_RESERVED_1D : opcode_t := "11101";
    constant OP_RESERVED_1E : opcode_t := "11110";
    constant OP_RESERVED_1F : opcode_t := "11111";

    ----------------------------------------------------------------
    -- 5/6. OPERAND SELECTORS
    ----------------------------------------------------------------
    -- Read Reg 1 (A):  0 = F2, 1 = F1
    constant A_SEL_F2 : std_logic := '0';
    constant A_SEL_F1 : std_logic := '1';

    -- Read Reg 2 (B): 0 = F2, 1 = F3 (matches DataPath_V8 drawing)
    constant B_SEL_F2 : b_sel_t := '0';
    constant B_SEL_F3 : b_sel_t := '1';

    -- Destination: F1 normally, F2 in SWAP phase 1
    constant RD_SEL_F1 : std_logic := '0';
    constant RD_SEL_F2 : std_logic := '1';

    constant SWAP_PHASE_0 : std_logic := '0';
    constant SWAP_PHASE_1 : std_logic := '1';

    ----------------------------------------------------------------
    -- 7. EX1 FORWARDING MUX SELECTORS
    ----------------------------------------------------------------
    constant FWD_A_ID  : fwd_sel_t := "00";
    constant FWD_A_EX1 : fwd_sel_t := "01";
    constant FWD_A_EX2 : fwd_sel_t := "10";
    constant FWD_A_WB  : fwd_sel_t := "11";
    constant FWD_B_ID  : fwd_sel_t := "00";
    constant FWD_B_EX1 : fwd_sel_t := "01";
    constant FWD_B_EX2 : fwd_sel_t := "10";
    constant FWD_B_WB  : fwd_sel_t := "11";

    ----------------------------------------------------------------
    -- 8. ALU SOURCE SELECTOR
    ----------------------------------------------------------------
    constant ALU_SRC2_FWD_B : std_logic := '0';
    constant ALU_SRC2_W2    : std_logic := '1';

    ----------------------------------------------------------------
    -- 9. WRITEBACK MUX SELECTOR   (MemtoReg: 0 = ALU, 1 = LD_Data)
    ----------------------------------------------------------------
    constant WB_SELECT_ALU : std_logic := '0';
    constant WB_SELECT_MEM : std_logic := '1';

    ----------------------------------------------------------------
    -- 10. SOFTWARE INTERRUPT INDEX
    ----------------------------------------------------------------
    constant INT_VECTOR_0 : std_logic := '0'; -- M[2]
    constant INT_VECTOR_1 : std_logic := '1'; -- M[3]

    ----------------------------------------------------------------
    -- 11. ALU OPERATION ENCODING  (== ALU_CONTROL plan; Member 3 must use
    --     exactly this table).  SWAP is expanded to PASS_B / PASS_A.
    ----------------------------------------------------------------
    constant ALU_NOP    : alu_op_t := "0000";
    constant ALU_PASS_A : alu_op_t := "0001"; -- SWAP phase 1 (A = Temp)
    constant ALU_PASS_B : alu_op_t := "0010"; -- MOV, LDM, SWAP phase 0
    constant ALU_NOT    : alu_op_t := "0011";
    constant ALU_INC    : alu_op_t := "0100";
    constant ALU_ADD    : alu_op_t := "0101";
    constant ALU_SUB    : alu_op_t := "0110"; -- SUB, CMP
    constant ALU_AND    : alu_op_t := "0111";
    constant ALU_SHL    : alu_op_t := "1000";
    constant ALU_SHR    : alu_op_t := "1001";
    constant ALU_SETC   : alu_op_t := "1010"; -- forces ALU C = 1

    ----------------------------------------------------------------
    -- 12. BRANCH TYPE ENCODING
    ----------------------------------------------------------------
    constant BR_NONE : branch_type_t := "00";
    constant BR_JZ   : branch_type_t := "01";
    constant BR_JN   : branch_type_t := "10";
    constant BR_JC   : branch_type_t := "11";
    -- JMP / CALL: Branch_Type = BR_NONE and Pred_Valid = '1'.

    ----------------------------------------------------------------
    -- 13. MEMORY / STACK CONTROL ENCODINGS
    ----------------------------------------------------------------
    constant MEM_ADDR_LS : std_logic := '0';
    constant MEM_ADDR_SP : std_logic := '1';
    constant MEM_WDATA_ST     : std_logic := '0';
    constant MEM_WDATA_SEQ_PC : std_logic := '1';
    constant SP_ADDR_SP     : std_logic := '0';
    constant SP_ADDR_SP_INC : std_logic := '1';
    constant SP_UPD_HOLD : sp_update_t := "00";
    constant SP_UPD_INC  : sp_update_t := "01";
    constant SP_UPD_DEC  : sp_update_t := "10";

    ----------------------------------------------------------------
    -- 13b. RECOVERY WINNER IDS  (age order: WB oldest, EX2 youngest)
    ----------------------------------------------------------------
    constant REC_NONE  : rec_src_t := "000";
    constant REC_RESET : rec_src_t := "001";
    constant REC_WB    : rec_src_t := "010"; -- RET / RTI at WB
    constant REC_MEM   : rec_src_t := "011"; -- INT/IRQ vector controller
    constant REC_EX2   : rec_src_t := "100"; -- branch / call / jmp misprediction

    ----------------------------------------------------------------
    -- 14. PIPELINE RECORDS  (Member 2 owns definitions)
    -- Control/event signals (Advance, Flush, Load) are NOT record fields.
    ----------------------------------------------------------------
    -- IF/ID (producer: Member 1, consumer: ID)
    type if_id_t is record
        w1         : word_t;
        w2         : word_t;
        pc         : addr_t;
        seq_pc     : addr_t;
        pred_pc    : addr_t;
        pred_taken : std_logic;
        pred_valid : std_logic;
        valid      : std_logic;
    end record;

    -- ID/EX1 keeps source use flags aligned with the forwarding inputs.
    type id_ex1_t is record
        pc            : addr_t;
        seq_pc        : addr_t;
        pred_pc       : addr_t;
        pred_taken    : std_logic;
        pred_valid    : std_logic;
        read_data1    : word_t;
        read_data2    : word_t;
        w2            : word_t;      -- FULL 32 bits; shortened only after EX1
        int_idx       : std_logic;
        use_a, use_b  : std_logic;
        rsrc1         : reg_id_t;    -- ACTUAL selected source ids
        rsrc2         : reg_id_t;
        rdst          : reg_id_t;
        alu_op        : alu_op_t;
        alu_src2      : std_logic;
        en_c          : std_logic;
        en_z          : std_logic;
        en_n          : std_logic;
        is_shift      : std_logic;
        is_swap       : std_logic;
        swap_phase    : std_logic;
        branch_type   : branch_type_t;
        is_mem_read   : std_logic;
        is_mem_write  : std_logic;
        io_read       : std_logic;
        io_write      : std_logic;
        mem_addr_sel  : std_logic;
        mem_wdata_sel : std_logic;
        sp_we         : std_logic;
        sp_addr_sel   : std_logic;
        sp_update_sel : sp_update_t;
        is_int        : std_logic;
        is_ret_rti    : std_logic;
        is_rti        : std_logic;
        is_hlt        : std_logic;
        reg_write     : std_logic;
        mem_to_reg    : std_logic;
        valid         : std_logic;
    end record;

    -- EX1/EX2 is 187 bits including Member 4's Option B IN payload; derive is_uncond from
    -- pred_valid and branch_type at branch resolution.
    type ex1_ex2_t is record
        alu_result    : word_t;
        input_data    : word_t;      -- Option B IN sample captured in EX1
        w2            : addr_t;      -- low 12 bits retained for EX2 target path
        base          : addr_t;
        st_data       : word_t;
        pc            : addr_t;
        seq_pc        : addr_t;
        pred_pc       : addr_t;
        pred_taken    : std_logic;
        pred_valid    : std_logic;
        alu_flags     : std_logic_vector(2 downto 0);  -- {C,N,Z}
        int_idx       : std_logic;
        rd            : reg_id_t;
        en_z          : std_logic;
        en_n          : std_logic;
        en_c_eff      : std_logic;
        branch_type   : branch_type_t;
        is_mem_read   : std_logic;
        is_mem_write  : std_logic;
        io_read       : std_logic;
        io_write      : std_logic;
        mem_addr_sel  : std_logic;
        mem_wdata_sel : std_logic;
        sp_we         : std_logic;
        sp_addr_sel   : std_logic;
        sp_update_sel : sp_update_t;
        is_int        : std_logic;
        is_ret_rti    : std_logic;
        is_rti        : std_logic;
        is_hlt        : std_logic;
        reg_write     : std_logic;
        mem_to_reg    : std_logic;
        valid         : std_logic;
    end record;

    -- EX2/MEM is 141 bits including Member 4's carried Option B IN payload.
    type ex2_mem_t is record
        ls_addr       : addr_t;
        alu_result    : word_t;
        input_data    : word_t;      -- Option B IN sample forwarded to MEM
        st_data       : word_t;
        seq_pc        : addr_t;
        int_idx       : std_logic;
        rd            : reg_id_t;
        is_mem_read   : std_logic;
        is_mem_write  : std_logic;
        io_read       : std_logic;
        io_write      : std_logic;
        mem_addr_sel  : std_logic;
        mem_wdata_sel : std_logic;
        sp_we         : std_logic;
        sp_addr_sel   : std_logic;
        sp_update_sel : sp_update_t;
        is_int        : std_logic;
        is_ret_rti    : std_logic;
        is_rti        : std_logic;
        is_hlt        : std_logic;
        reg_write     : std_logic;
        mem_to_reg    : std_logic;
        valid         : std_logic;
    end record;

    -- MEM selects the final word before this 40-bit boundary.
    -- For RET/RTI the word carries the popped PC and flags.
    type mem_wb_t is record
        data       : word_t;
        rd         : reg_id_t;
        reg_write  : std_logic;
        is_ret_rti : std_logic;
        is_rti     : std_logic;
        is_hlt     : std_logic;
        valid      : std_logic;
    end record;

    function select_wb_data(alu_value, load_value : word_t;
                            mem_to_reg, is_return : std_logic) return word_t;

    constant IF_ID_BUBBLE : if_id_t := (
        w1 => (others => '0'), 
	w2 => (others => '0'),
        pc => (others => '0'), 
	seq_pc => (others => '0'),
        pred_pc => (others => '0'),
        pred_taken => '0', 
	pred_valid => '0', 
	valid => '0');

    constant ID_EX1_BUBBLE : id_ex1_t := (
        pc => (others => '0'),
	seq_pc => (others => '0'),
        pred_pc => (others => '0'), 
	pred_taken => '0', pred_valid => '0',
        read_data1 => (others => '0'), 
	read_data2 => (others => '0'),
        w2 => (others => '0'), 
	int_idx => '0',
        use_a => '0', use_b => '0',
        rsrc1 => "000", 
	rsrc2 => "000", 
	rdst => "000",
        alu_op => ALU_NOP, 
	alu_src2 => ALU_SRC2_FWD_B,
        en_c => '0', 
	en_z => '0', 
	en_n => '0',
        is_shift => '0', 
	is_swap => '0', 
	swap_phase => '0',
        branch_type => BR_NONE,
        is_mem_read => '0', 
	is_mem_write => '0',
        io_read => '0', 
	io_write => '0',
        mem_addr_sel => MEM_ADDR_LS, 
	mem_wdata_sel => MEM_WDATA_ST,
        sp_we => '0', 
	sp_addr_sel => SP_ADDR_SP, 
	sp_update_sel => SP_UPD_HOLD,
        is_int => '0', 
	is_ret_rti => '0', 
	is_rti => '0', 
	is_hlt => '0',
        reg_write => '0', 
	mem_to_reg => WB_SELECT_ALU, 
	valid => '0');

    constant MEM_WB_BUBBLE : mem_wb_t := (
        data => (others => '0'), rd => "000", reg_write => '0',
        is_ret_rti => '0', is_rti => '0', is_hlt => '0', valid => '0');

    constant EX1_EX2_BUBBLE : ex1_ex2_t := (
        alu_result => (others => '0'), input_data => (others => '0'),
        w2 => (others => '0'), base => (others => '0'), st_data => (others => '0'),
        pc => (others => '0'), seq_pc => (others => '0'), pred_pc => (others => '0'),
        pred_taken => '0', pred_valid => '0', alu_flags => (others => '0'), int_idx => '0',
        rd => "000", en_z => '0', en_n => '0', en_c_eff => '0', branch_type => BR_NONE,
        is_mem_read => '0', is_mem_write => '0', io_read => '0', io_write => '0',
        mem_addr_sel => MEM_ADDR_LS, mem_wdata_sel => MEM_WDATA_ST, sp_we => '0',
        sp_addr_sel => SP_ADDR_SP, sp_update_sel => SP_UPD_HOLD, is_int => '0',
        is_ret_rti => '0', is_rti => '0', is_hlt => '0', reg_write => '0',
        mem_to_reg => WB_SELECT_ALU, valid => '0');

    constant EX2_MEM_BUBBLE : ex2_mem_t := (
        ls_addr => (others => '0'), alu_result => (others => '0'), input_data => (others => '0'),
        st_data => (others => '0'), seq_pc => (others => '0'), int_idx => '0', rd => "000",
        is_mem_read => '0', is_mem_write => '0', io_read => '0', io_write => '0',
        mem_addr_sel => MEM_ADDR_LS, mem_wdata_sel => MEM_WDATA_ST, sp_we => '0',
        sp_addr_sel => SP_ADDR_SP, sp_update_sel => SP_UPD_HOLD, is_int => '0',
        is_ret_rti => '0', is_rti => '0', is_hlt => '0', reg_write => '0',
        mem_to_reg => WB_SELECT_ALU, valid => '0');

    ----------------------------------------------------------------
    -- 15. HELPER FUNCTIONS
    ----------------------------------------------------------------
    function get_opcode(instruction : word_t) return opcode_t;
    function get_reg_field_26_24(instruction : word_t) return reg_id_t;
    function get_reg_field_23_21(instruction : word_t) return reg_id_t;
    function get_reg_field_20_18(instruction : word_t) return reg_id_t;
    function get_int_index(instruction : word_t) return std_logic;
    function is_legal_opcode(opcode : opcode_t) return boolean;
    function is_reserved_opcode(opcode : opcode_t) return boolean;
    function is_two_word_instruction(opcode : opcode_t) return boolean;
    function instruction_length(opcode : opcode_t) return natural;
    function is_branch_instruction(opcode : opcode_t) return boolean;
    function is_conditional_branch(opcode : opcode_t) return boolean;
    function is_uncond_branch(opcode : opcode_t) return boolean; -- JMP, CALL
    function is_control_transfer(opcode : opcode_t) return boolean;
    function is_predicted_branch(opcode : opcode_t) return boolean;
    function is_serializing(opcode : opcode_t) return boolean;
    function branch_type_of(opcode : opcode_t) return branch_type_t;

end package isa_pkg;


package body isa_pkg is
    function select_wb_data(alu_value, load_value : word_t;
                            mem_to_reg, is_return : std_logic) return word_t is
    begin
        if mem_to_reg = WB_SELECT_MEM or is_return = '1' then
            return load_value;
        end if;
        return alu_value;
    end function;


    function get_opcode(instruction : word_t) return opcode_t is
        variable field : opcode_t;
    begin
        field := instruction(OPCODE_MSB downto OPCODE_LSB);
        return field;
    end function;

    function get_reg_field_26_24(instruction : word_t) return reg_id_t is
        variable field : reg_id_t;
    begin
        field := instruction(REG_FIELD_26_24_MSB downto REG_FIELD_26_24_LSB);
        return field;
    end function;

    function get_reg_field_23_21(instruction : word_t) return reg_id_t is
        variable field : reg_id_t;
    begin
        field := instruction(REG_FIELD_23_21_MSB downto REG_FIELD_23_21_LSB);
        return field;
    end function;

    function get_reg_field_20_18(instruction : word_t) return reg_id_t is
        variable field : reg_id_t;
    begin
        field := instruction(REG_FIELD_20_18_MSB downto REG_FIELD_20_18_LSB);
        return field;
    end function;

    function get_int_index(instruction : word_t) return std_logic is
    begin
        return instruction(INT_INDEX_BIT);
    end function;

    function is_legal_opcode(opcode : opcode_t) return boolean is
    begin
        case opcode is
            when OP_NOP | OP_HLT | OP_SETC | OP_IN | OP_OUT | OP_NOT |
                 OP_INC | OP_MOV | OP_SWAP | OP_ADD | OP_SUB | OP_AND |
                 OP_IADD | OP_CMP | OP_SHR | OP_SHL | OP_PUSH | OP_POP |
                 OP_LDM | OP_LDD | OP_STD | OP_JZ | OP_JN | OP_JC |
                 OP_JMP | OP_CALL | OP_RET | OP_INT | OP_RTI =>
                return true;
            when others =>
                return false;
        end case;
    end function;

    function is_reserved_opcode(opcode : opcode_t) return boolean is
    begin
        return not is_legal_opcode(opcode);
    end function;

    function is_two_word_instruction(opcode : opcode_t) return boolean is
    begin
        case opcode is
            when OP_IADD | OP_SHR | OP_SHL | OP_LDM | OP_LDD | OP_STD |
                 OP_JZ | OP_JN | OP_JC | OP_JMP | OP_CALL =>
                return true;
            when others =>
                return false;
        end case;
    end function;

    function instruction_length(opcode : opcode_t) return natural is
    begin
        if is_two_word_instruction(opcode) then
            return INSTRUCTION_2W;
        else
            return INSTRUCTION_1W;
        end if;
    end function;

    function is_branch_instruction(opcode : opcode_t) return boolean is
    begin
        case opcode is
            when OP_JZ | OP_JN | OP_JC | OP_JMP => return true;
            when others => return false;
        end case;
    end function;

    function is_conditional_branch(opcode : opcode_t) return boolean is
    begin
        case opcode is
            when OP_JZ | OP_JN | OP_JC => return true;
            when others => return false;
        end case;
    end function;

    function is_uncond_branch(opcode : opcode_t) return boolean is
    begin
        return opcode = OP_JMP or opcode = OP_CALL;
    end function;

    function is_control_transfer(opcode : opcode_t) return boolean is
    begin
        case opcode is
            when OP_JZ | OP_JN | OP_JC | OP_JMP | OP_CALL |
                 OP_RET | OP_INT | OP_RTI => return true;
            when others => return false;
        end case;
    end function;

    function is_predicted_branch(opcode : opcode_t) return boolean is
    begin
        case opcode is
            when OP_JZ | OP_JN | OP_JC | OP_JMP | OP_CALL => return true;
            when others => return false;
        end case;
    end function;

    function is_serializing(opcode : opcode_t) return boolean is
    begin
        case opcode is
            when OP_INT | OP_RET | OP_RTI | OP_HLT => return true;
            when others => return false;
        end case;
    end function;

    function branch_type_of(opcode : opcode_t) return branch_type_t is
    begin
        case opcode is
            when OP_JZ  => return BR_JZ;
            when OP_JN  => return BR_JN;
            when OP_JC  => return BR_JC;
            when others => return BR_NONE;
        end case;
    end function;

end package body isa_pkg;
