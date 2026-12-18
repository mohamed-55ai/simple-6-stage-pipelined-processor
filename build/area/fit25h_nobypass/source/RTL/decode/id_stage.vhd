library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Selects the registers an instruction actually names.  The SAME selected
-- ids go to the register file, the HDU and the Forward Unit (via ID/EX1).
entity operand_selectors is
    port (
        instruction      : in  word_t;      -- IF/ID.W1
        Use_Rdst_As_Src1 : in  std_logic;   -- A : 0=F2, 1=F1
        B_Select         : in  b_sel_t;     -- B : 0=F2, 1=F3 (diagram)
        Is_Swap          : in  std_logic;
        Swap_Phase       : in  std_logic;
        Is_Use_Rs        : in  std_logic;
        Is_Use_Rt        : in  std_logic;

        Rsrc1            : out reg_id_t;
        Rsrc2            : out reg_id_t;
        Rdst             : out reg_id_t;
        Uses_Rsrc1       : out std_logic;
        Uses_Rsrc2       : out std_logic
    );
end entity operand_selectors;

architecture rtl of operand_selectors is
    signal f1, f2, f3 : reg_id_t;
begin
    f1 <= get_reg_field_26_24(instruction);
    f2 <= get_reg_field_23_21(instruction);
    f3 <= get_reg_field_20_18(instruction);

    Rsrc1 <= f1 when Use_Rdst_As_Src1 = A_SEL_F1 else f2;

    with B_Select select
        Rsrc2 <= f3 when B_SEL_F3,
                 f2 when others;

    -- Only SWAP phase 1 writes the F2 register.
    Rdst <= f2 when (Is_Swap = '1' and Swap_Phase = SWAP_PHASE_1) else f1;

    Uses_Rsrc1 <= Is_Use_Rs;
    Uses_Rsrc2 <= Is_Use_Rt;
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity swap_controller is
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        kill         : in  std_logic;   -- older recovery winner: cancel IF/ID
        ifid_valid   : in  std_logic;
        is_swap      : in  std_logic;   -- decoded SWAP (already valid-gated)
        issue_ok     : in  std_logic;   -- HDU: ID/EX1 can accept this cycle
        swap_phase   : out std_logic;
        micro_fire   : out std_logic;
        id_consumes  : out std_logic;
        swap_active  : out std_logic    -- between phase 0 and phase 1
    );
end entity swap_controller;

architecture rtl of swap_controller is
    signal phase : std_logic := SWAP_PHASE_0;
    signal fire  : std_logic;
begin
    fire <= ifid_valid and issue_ok and (not kill) and (not reset);

    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' or kill = '1' then
                phase <= SWAP_PHASE_0;
            elsif fire = '1' and is_swap = '1' then
                phase <= not phase;        -- 0 -> 1 -> 0
            end if;
        end if;
    end process;

    swap_phase  <= phase;
    micro_fire  <= fire;
    id_consumes <= fire when (is_swap = '0' or phase = SWAP_PHASE_1) else '0';
    swap_active <= phase;
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Decode wrapper: decoder + operand selectors + register file + SWAP
-- controller.  Produces the ID/EX1 next-record and the events Fetch/HDU use.
entity id_stage is
    generic (g_late_rf_read : boolean := false);
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        if_id        : in  if_id_t;
        kill         : in  std_logic;     -- selected recovery winner (any)
        issue_ok     : in  std_logic;     -- HDU: no hazard, ID/EX1 can accept

        -- WB -> RF write port (+ WB->ID bypass)
        rf_we        : in  std_logic;
        wb_rd        : in  reg_id_t;
        wb_data      : in  word_t;

        id_ex1_next  : out id_ex1_t;
        id_consumes  : out std_logic;     -- to Fetch (Can_Advance)
        micro_fire   : out std_logic;
        swap_phase   : out std_logic;
        swap_active  : out std_logic;
        id_valid     : out std_logic;     -- IF/ID occupied
        id_is_hlt    : out std_logic;     -- live HLT in ID (valid-gated)
        id_use_a     : out std_logic;     -- for HDU
        id_use_b     : out std_logic;
        id_rsrc1     : out reg_id_t;
        id_rsrc2     : out reg_id_t;
        regs         : out reg_array_t;
        ex_rsrc1, ex_rsrc2 : in reg_id_t;
        ex_data1, ex_data2 : out word_t
    );
end entity id_stage;

architecture rtl of id_stage is
    signal opcode : opcode_t;

    signal mem_addr_sel, mem_wdata_sel, sp_we, sp_addr_sel : std_logic;
    signal sp_update_sel : sp_update_t;
    signal is_mem_read, is_mem_write : std_logic;
    signal is_int, is_rti, is_ret_rti, is_hlt : std_logic;
    signal branch_type : branch_type_t;
    signal alu_src2, en_z, en_n, en_c, is_shift, is_swap : std_logic;
    signal alu_op : alu_op_t;
    signal io_read, io_write, reg_write, mem_to_reg : std_logic;
    signal use_rs, use_rt, a_sel : std_logic;
    signal b_sel : b_sel_t;
    signal is_reserved : std_logic;

    signal rsrc1, rsrc2, rdst : reg_id_t;
    signal uses1, uses2 : std_logic;
    signal rdata_a, rdata_b : word_t;
    signal rf_addr_a, rf_addr_b : reg_id_t;
    signal phase, fire : std_logic;
begin
    opcode <= get_opcode(if_id.w1);

    u_dec : entity work.opcode_decoder
        port map (
            opcode => opcode, valid => if_id.valid, swap_phase => phase,
            Mem_Addr_Sel => mem_addr_sel, Mem_WData_Sel => mem_wdata_sel,
            SP_WE => sp_we, SP_Update_Sel => sp_update_sel,
            SP_Addr_Sel => sp_addr_sel,
            Is_MEM_Read => is_mem_read, Is_MEM_Write => is_mem_write,
            Is_INT => is_int, Branch_Type => branch_type,
            Is_Uncond => open, Is_RTI => is_rti,
            Is_RET_RTI => is_ret_rti, Is_HLT => is_hlt,
            ALU_Src2 => alu_src2, ALU_Op => alu_op,
            En_Z => en_z, En_N => en_n, En_C => en_c,
            Is_Shift => is_shift, Is_Swap => is_swap,
            IO_Read => io_read, IO_Write => io_write,
            RegWrite => reg_write, MemtoReg => mem_to_reg,
            Is_Use_Rs => use_rs, Is_Use_Rt => use_rt,
            Use_Rdst_As_Src1 => a_sel, B_Select => b_sel,
            Is_Reserved => is_reserved);

    u_sel : entity work.operand_selectors
        port map (
            instruction => if_id.w1, Use_Rdst_As_Src1 => a_sel,
            B_Select => b_sel, Is_Swap => is_swap, Swap_Phase => phase,
            Is_Use_Rs => use_rs, Is_Use_Rt => use_rt,
            Rsrc1 => rsrc1, Rsrc2 => rsrc2, Rdst => rdst,
            Uses_Rsrc1 => uses1, Uses_Rsrc2 => uses2);

    rf_addr_a <= ex_rsrc1 when g_late_rf_read else rsrc1;
    rf_addr_b <= ex_rsrc2 when g_late_rf_read else rsrc2;
    ex_data1 <= rdata_a;
    ex_data2 <= rdata_b;
    -- In EX1 the forwarding unit already supplies WB data on a collision.
    u_rf : entity work.register_file generic map (g_wb_bypass => not g_late_rf_read)
        port map (
            clk => clk, reset => reset,
            raddr_a => rf_addr_a, raddr_b => rf_addr_b,
            rdata_a => rdata_a, rdata_b => rdata_b,
            we => rf_we, waddr => wb_rd, wdata => wb_data, regs => regs);

    u_swap : entity work.swap_controller
        port map (
            clk => clk, reset => reset, kill => kill,
            ifid_valid => if_id.valid, is_swap => is_swap,
            issue_ok => issue_ok, swap_phase => phase,
            micro_fire => fire, id_consumes => id_consumes,
            swap_active => swap_active);

    micro_fire <= fire;
    swap_phase <= phase;
    id_valid   <= if_id.valid;
    id_is_hlt  <= is_hlt;
    id_use_a   <= uses1;
    id_use_b   <= uses2;
    id_rsrc1   <= rsrc1;
    id_rsrc2   <= rsrc2;

    id_ex1_next <= (
        pc            => if_id.pc,
        seq_pc        => if_id.seq_pc,
        pred_taken    => if_id.pred_taken,
        pred_valid    => if_id.pred_valid,
        read_data1    => rdata_a,
        read_data2    => rdata_b,
        w2            => if_id.w2,                 -- full 32 bits
        int_idx       => get_int_index(if_id.w1),
        use_a         => uses1,
        use_b         => uses2,
        rsrc1         => rsrc1,
        rsrc2         => rsrc2,
        rdst          => rdst,
        alu_op        => alu_op,
        alu_src2      => alu_src2,
        en_c          => en_c,
        en_z          => en_z,
        en_n          => en_n,
        is_shift      => is_shift,
        is_swap       => is_swap,
        swap_phase    => phase,
        branch_type   => branch_type,
        ctrl => (
            is_mem_read   => is_mem_read,
            is_mem_write  => is_mem_write,
            io_read       => io_read,
            io_write      => io_write,
            mem_addr_sel  => mem_addr_sel,
            mem_wdata_sel => mem_wdata_sel,
            sp_we         => sp_we,
            sp_addr_sel   => sp_addr_sel,
            sp_update_sel => sp_update_sel,
            is_int        => is_int,
            is_ret_rti    => is_ret_rti,
            is_rti        => is_rti,
            is_hlt        => is_hlt,
            reg_write     => reg_write,
            mem_to_reg    => mem_to_reg),
        valid         => fire);
end architecture rtl;
