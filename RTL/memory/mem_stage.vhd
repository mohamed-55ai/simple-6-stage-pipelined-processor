library ieee;
use ieee.std_logic_1164.all;

entity mem_stage is
    generic (
        g_owner_data_code  : std_logic_vector(1 downto 0) := "10";
        g_owner_int_code   : std_logic_vector(1 downto 0) := "11";
        g_lockstep_ram : boolean := false
    );
    port (
        clk                    : in  std_logic;
        reset                  : in  std_logic;
        mem_valid              : in  std_logic;
        mem_advance            : in  std_logic;
        older_kill             : in  std_logic;
        l_s_addr               : in  std_logic_vector(11 downto 0);
        alu_result             : in  std_logic_vector(31 downto 0);
        st_data                : in  std_logic_vector(31 downto 0);
        seq_pc                 : in  std_logic_vector(11 downto 0);
        int_idx                : in  std_logic;
        rd                     : in  std_logic_vector(2 downto 0);
        is_mem_read            : in  std_logic;
        is_mem_write           : in  std_logic;
        io_read                : in  std_logic;
        io_write               : in  std_logic;
        mem_addr_sel           : in  std_logic;
        mem_wdata_sel          : in  std_logic;
        sp_we                  : in  std_logic;
        sp_addr_sel            : in  std_logic;
        sp_update_sel          : in  std_logic_vector(1 downto 0);
        is_int                 : in  std_logic;
        is_ret_rti             : in  std_logic;
        is_rti                 : in  std_logic;
        is_hlt                 : in  std_logic;
        regwrite               : in  std_logic;
        memtoreg               : in  std_logic;
        ex2_mem_input_data     : in  std_logic_vector(31 downto 0);
        current_ccr            : in  std_logic_vector(3 downto 0);
        intr                   : in  std_logic;
        final_halted           : in  std_logic;
        data_read_accepted     : in  std_logic;
        write_accepted         : in  std_logic;
        resp_valid             : in  std_logic;
        resp_owner             : in  std_logic_vector(1 downto 0);
        resp_addr              : in  std_logic_vector(11 downto 0);
        resp_data              : in  std_logic_vector(31 downto 0);
        int_write_accepted     : in  std_logic;
        int_read_accepted      : in  std_logic;
        stages_empty           : in  std_logic;
        fetch_idle             : in  std_logic;
        partial_header         : in  std_logic;
        w1_outstanding         : in  std_logic;
        boot_pc_load           : in  std_logic;
        boot_pc                : in  std_logic_vector(11 downto 0);
        packet_fire            : in  std_logic;
        candidate_seq_pc       : in  std_logic_vector(11 downto 0);
        pred_taken             : in  std_logic;
        pred_pc                : in  std_logic_vector(11 downto 0);
        recovery_valid         : in  std_logic;
        recovery_pc            : in  std_logic_vector(11 downto 0);
        data_read_req          : out std_logic;
        data_write_req         : out std_logic;
        data_addr              : out std_logic_vector(11 downto 0);
        data_wdata             : out std_logic_vector(31 downto 0);
        int_read_req           : out std_logic;
        int_write_req          : out std_logic;
        int_addr               : out std_logic_vector(11 downto 0);
        int_wdata              : out std_logic_vector(31 downto 0);
        int_busy               : out std_logic;
        int_active             : out std_logic;
        irq_drain              : out std_logic;
        irq_allow_w2           : out std_logic;
        irq_pending            : out std_logic;
        irq_resume_pc          : out std_logic_vector(11 downto 0);
        int_recovery_valid     : out std_logic;
        int_recovery_pc        : out std_logic_vector(11 downto 0);
        sw_int_consume         : out std_logic;
        sp_value               : out std_logic_vector(31 downto 0);
        out_port               : out std_logic_vector(31 downto 0);
        mem_data_stall         : out std_logic;
        mem_stall              : out std_logic;
        mem_done               : out std_logic;
        mem_load_data          : out std_logic_vector(31 downto 0);
        ld_data                : out std_logic_vector(31 downto 0);
        rti_pc                 : out std_logic_vector(11 downto 0);
        rti_ccr                : out std_logic_vector(3 downto 0);
        wb_alu_result          : out std_logic_vector(31 downto 0);
        wb_rd                  : out std_logic_vector(2 downto 0);
        wb_regwrite            : out std_logic;
        wb_memtoreg            : out std_logic;
        wb_is_ret_rti          : out std_logic;
        wb_is_rti              : out std_logic;
        wb_is_hlt              : out std_logic;
        wb_valid               : out std_logic
    );
end entity mem_stage;

architecture structural of mem_stage is
    signal int_busy_int         : std_logic;
    signal int_active_int       : std_logic;
    signal irq_drain_int        : std_logic;
    signal irq_allow_w2_int     : std_logic;
    signal irq_pending_int      : std_logic;
    signal irq_resume_pc_int    : std_logic_vector(11 downto 0);
    signal int_read_req_int     : std_logic;
    signal int_write_req_int    : std_logic;
    signal int_sp_we_int        : std_logic;
    signal int_sp_addr_sel_int  : std_logic;
    signal int_sp_update_sel_int: std_logic_vector(1 downto 0);
    signal int_sp_commit_int    : std_logic;
    signal int_vector_select    : std_logic_vector(1 downto 0);
    signal int_idx_saved        : std_logic;
    signal saved_return_pc      : std_logic_vector(11 downto 0);
    signal saved_ccr            : std_logic_vector(3 downto 0);
    signal int_load_pc          : std_logic;
    signal int_load_pc_value    : std_logic_vector(11 downto 0);
    signal sw_int_consume_int   : std_logic;
    signal pipe_sp_commit_int   : std_logic;
    signal sp_mem_addr_int      : std_logic_vector(11 downto 0);
    signal selected_mem_addr    : std_logic_vector(11 downto 0);
    signal selected_mem_wdata   : std_logic_vector(31 downto 0);
    signal mem_addr_select_int  : std_logic_vector(1 downto 0);
    signal mem_wdata_select_int : std_logic_vector(1 downto 0);
    signal int_frame_int        : std_logic_vector(31 downto 0);
    signal vector_addr_int      : std_logic_vector(11 downto 0);
    signal rti_pc_int           : std_logic_vector(11 downto 0);
    signal rti_ccr_int          : std_logic_vector(3 downto 0);
    signal mem_load_data_int    : std_logic_vector(31 downto 0);
    signal ld_data_int          : std_logic_vector(31 downto 0);
    signal data_read_req_int    : std_logic;
    signal data_write_req_int   : std_logic;
    signal data_resp_valid_int  : std_logic;
    signal int_resp_valid_int   : std_logic;
    signal sw_int_valid_int     : std_logic;
    signal mem_data_stall_int   : std_logic;
    signal mem_stall_int        : std_logic;
    signal mem_done_int         : std_logic;
    signal wb_valid_int         : std_logic;
begin
    data_resp_valid_int <= '1' when resp_valid = '1'
                           and resp_owner = g_owner_data_code else '0';
    int_resp_valid_int <= '1' when resp_valid = '1'
                          and resp_owner = g_owner_int_code else '0';
    sw_int_valid_int <= mem_valid and is_int;

    process (int_write_req_int, int_read_req_int, mem_addr_sel, mem_wdata_sel)
    begin
        mem_addr_select_int <= '0' & mem_addr_sel;
        mem_wdata_select_int <= '0' & mem_wdata_sel;
        if int_write_req_int = '1' then
            mem_addr_select_int <= "01";
            mem_wdata_select_int <= "10";
        elsif int_read_req_int = '1' then
            mem_addr_select_int <= "10";
        end if;
    end process;

    int_busy <= int_busy_int;
    int_active <= int_active_int;
    irq_drain <= irq_drain_int;
    irq_allow_w2 <= irq_allow_w2_int;
    irq_pending <= irq_pending_int;
    irq_resume_pc <= irq_resume_pc_int;
    int_recovery_valid <= int_load_pc;
    int_recovery_pc <= int_load_pc_value;
    sw_int_consume <= sw_int_consume_int;
    mem_data_stall <= mem_data_stall_int;
    mem_stall <= mem_stall_int;
    mem_done <= mem_done_int;
    mem_load_data <= mem_load_data_int;
    ld_data <= ld_data_int;
    rti_pc <= rti_pc_int;
    rti_ccr <= rti_ccr_int;
    wb_valid <= wb_valid_int;
    wb_alu_result <= alu_result;
    wb_rd <= rd;
    wb_regwrite <= regwrite and wb_valid_int;
    wb_memtoreg <= memtoreg;
    wb_is_ret_rti <= is_ret_rti and wb_valid_int;
    wb_is_rti <= is_rti and wb_valid_int;
    wb_is_hlt <= is_hlt and wb_valid_int;
    data_read_req <= data_read_req_int;
    data_write_req <= data_write_req_int;
    data_addr <= selected_mem_addr;
    data_wdata <= selected_mem_wdata;
    int_read_req <= int_read_req_int;
    int_write_req <= int_write_req_int;
    int_addr <= selected_mem_addr;
    int_wdata <= selected_mem_wdata;

    mem_stall_int <= mem_data_stall_int or int_busy_int;
    mem_done_int <= '1' when reset = '0' and mem_valid = '1' and older_kill = '0'
                    and mem_stall_int = '0' and is_int = '0' else '0';
    wb_valid_int <= mem_done_int;

    -- WB validity suppresses this value for empty or killed MEM entries.
    ld_data_int <= ex2_mem_input_data when io_read = '1' else mem_load_data_int;

    u_output : entity work.output_interface(rtl)
        port map (
            clk => clk, reset => reset, mem_valid => mem_valid,
            io_write => io_write, older_kill => older_kill,
            mem_advance => mem_advance, st_data => st_data,
            out_port => out_port
        );

    u_stack : entity work.stack_control(rtl)
        port map (
            CLK => clk, Reset => reset, INT_MEM_Active => int_active_int,
            EX2_MEM_Valid => mem_valid, SP_WE_DAI => sp_we, SP_Addr_Sel_DAI => sp_addr_sel,
            SP_Update_Sel_DAI => sp_update_sel,
            SP_CommitDAI => pipe_sp_commit_int,
            INT_PUSH_FRAME => int_write_req_int, SP_WE_INT => int_sp_we_int,
            SP_Addr_Sel_INT => int_sp_addr_sel_int,
            SP_Update_Sel_INT => int_sp_update_sel_int,
            SP_CommitINT => int_sp_commit_int,
            SP_Current => sp_value, SP_Mem_addr => sp_mem_addr_int
        );

    -- Standalone clients may hold the slot after completion or
    -- return responses out of order. Keep the buffered protocol there.
    buffered : if not g_lockstep_ram generate
        u_data_access : entity work.data_access_control(rtl)
            port map (
                clk => clk, reset => reset, mem_valid => mem_valid,
                mem_advance => mem_advance, older_kill => older_kill,
                int_active => int_active_int, is_mem_read => is_mem_read,
                is_mem_write => is_mem_write, data_addr => selected_mem_addr,
                data_wdata => selected_mem_wdata, sp_we => sp_we,
                data_read_accepted => data_read_accepted,
                write_accepted => write_accepted,
                data_resp_valid => data_resp_valid_int, data_resp_addr => resp_addr,
                data_resp_data => resp_data, data_read_req => data_read_req_int,
                data_write_req => data_write_req_int, mem_data_stall => mem_data_stall_int,
                mem_load_data => mem_load_data_int,
                pipe_sp_commit => pipe_sp_commit_int
            );

    end generate;

    -- The core has one synchronous RAM and stalls all stages together.
    -- A DATA response belongs to the held slot, which advances on that
    -- same edge. The RAM owner tag is the only pending state required.
    lockstep : if g_lockstep_ram generate
        signal live, read_wait, write_wait : std_logic;
    begin
        live <= mem_valid and not older_kill and not int_active_int and not reset;
        read_wait <= live and is_mem_read and not data_resp_valid_int;
        write_wait <= live and is_mem_write and not write_accepted;
        data_read_req_int <= read_wait;
        data_write_req_int <= live and is_mem_write;
        mem_data_stall_int <= read_wait or write_wait;
        mem_load_data_int <= resp_data;
        pipe_sp_commit_int <= live and sp_we and
            ((is_mem_read and data_resp_valid_int) or (is_mem_write and write_accepted));

        -- synthesis translate_off
        check_slot : process(clk)
        begin
            if rising_edge(clk) and reset = '0' then
                assert not (mem_valid = '1' and is_mem_read = '1' and is_mem_write = '1')
                    report "Simultaneous MEM read and write control" severity failure;
                if data_resp_valid_int = '1' then
                    assert mem_valid = '1' and is_mem_read = '1' and
                           resp_addr = selected_mem_addr
                        report "RAM response lost its MEM slot" severity failure;
                end if;
                if live = '1' and (data_resp_valid_int = '1' or write_accepted = '1') then
                    assert mem_advance = '1'
                        report "Completed RAM transaction held in MEM" severity failure;
                end if;
            end if;
        end process;
        -- synthesis translate_on
    end generate;

    u_frame_vector : entity work.frame_vector_path(rtl)
        port map (
            saved_ccr => saved_ccr, saved_return_pc => saved_return_pc,
            int_idx => int_idx_saved, vector_select => int_vector_select,
            l_s_addr => l_s_addr, sp_mem_addr => sp_mem_addr_int,
            mem_addr_select => mem_addr_select_int,
            st_data => st_data, seq_pc => seq_pc, int_frame => int_frame_int,
            vector_addr => vector_addr_int, mem_addr => selected_mem_addr,
            mem_wdata_select => mem_wdata_select_int,
            mem_wdata => selected_mem_wdata, ram_read_data => mem_load_data_int,
            rti_pc => rti_pc_int, rti_ccr => rti_ccr_int
        );

    u_interrupts : entity work.interrupt_controller(rtl)
        port map (
            clk => clk, reset => reset, older_kill => older_kill,
            sw_int_valid => sw_int_valid_int,
            sw_int_seq_pc => seq_pc, sw_int_idx => int_idx,
            current_ccr => current_ccr, intr => intr,
            final_halted => final_halted, stages_empty => stages_empty,
            fetch_idle => fetch_idle, partial_header => partial_header,
            w1_outstanding => w1_outstanding, boot_pc_load => boot_pc_load,
            boot_pc => boot_pc, packet_fire => packet_fire,
            candidate_seq_pc => candidate_seq_pc,
            candidate_pred_taken => pred_taken,
            candidate_pred_pc => pred_pc,
            older_recovery_valid => recovery_valid,
            older_recovery_pc => recovery_pc,
            int_write_accepted => int_write_accepted,
            int_read_accepted => int_read_accepted,
            int_resp_valid => int_resp_valid_int, int_resp_data => resp_data,
            int_busy => int_busy_int, int_active => int_active_int,
            irq_drain => irq_drain_int, irq_allow_w2 => irq_allow_w2_int,
            int_write_req => int_write_req_int,
            int_read_req => int_read_req_int, int_sp_we => int_sp_we_int,
            int_sp_addr_sel => int_sp_addr_sel_int,
            int_sp_update_sel => int_sp_update_sel_int,
            int_sp_commit => int_sp_commit_int,
            int_vector_select => int_vector_select,
            int_idx_saved => int_idx_saved,
            saved_return_pc => saved_return_pc, saved_ccr => saved_ccr,
            int_load_pc => int_load_pc, int_load_pc_value => int_load_pc_value,
            sw_int_consume => sw_int_consume_int,
            drain_resume_pc => irq_resume_pc_int, irq_pending => irq_pending_int
        );
end architecture structural;