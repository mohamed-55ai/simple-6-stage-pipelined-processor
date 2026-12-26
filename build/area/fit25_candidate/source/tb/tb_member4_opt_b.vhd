library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_member4_opt_b is
end entity tb_member4_opt_b;

architecture test of tb_member4_opt_b is
    type ram_t is array (0 to 4095) of std_logic_vector(31 downto 0);

    signal clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal test_done : std_logic := '0';

    signal ex1_valid, ex1_io_read, ex1_older_kill, ex1_advance : std_logic := '0';
    signal in_port, input_data : std_logic_vector(31 downto 0) := (others => '0');
    signal out_valid, out_io_write, out_older_kill, out_advance : std_logic := '0';
    signal out_st_data, out_port : std_logic_vector(31 downto 0) := (others => '0');

    signal mem_valid, mem_advance, older_kill, int_active : std_logic := '0';
    signal is_mem_read, is_mem_write, sp_we : std_logic := '0';
    signal mem_l_s_addr, data_addr, sp_mem_addr : std_logic_vector(11 downto 0) := (others => '0');
    signal st_data, data_wdata, mem_load_data : std_logic_vector(31 downto 0) := (others => '0');
    signal mem_addr_sel, mem_wdata_sel, sp_addr_sel : std_logic := '0';
    signal sp_update_sel : std_logic_vector(1 downto 0) := "00";
    signal data_read_req, data_write_req, mem_data_stall, pipe_sp_commit : std_logic;
    signal data_read_accepted, write_accepted : std_logic;
    signal data_resp_valid : std_logic := '0';
    signal data_resp_addr : std_logic_vector(11 downto 0) := (others => '0');
    signal data_resp_data : std_logic_vector(31 downto 0) := (others => '0');
    signal sp_value : std_logic_vector(31 downto 0);
    signal data_write_count, data_read_count, pipe_commit_count : integer := 0;
    signal ram : ram_t := (others => (others => '0'));

    signal int_stack_active, int_sp_we, int_sp_addr_sel, int_sp_commit : std_logic;
    signal int_sp_update_sel : std_logic_vector(1 downto 0);
    signal int_index, int_index_saved : std_logic := '0';
    signal saved_return_pc, irq_resume_pc, int_load_pc_value : std_logic_vector(11 downto 0);
    signal saved_ccr, current_ccr : std_logic_vector(3 downto 0) := (others => '0');
    signal vector_select : std_logic_vector(1 downto 0);
    signal vector_addr, mem_addr, rti_pc : std_logic_vector(11 downto 0);
    signal rti_ccr : std_logic_vector(3 downto 0);
    signal int_frame, mem_wdata, frame_read_data : std_logic_vector(31 downto 0);
    signal mem_addr_select, mem_wdata_select : std_logic_vector(1 downto 0) := "00";

    signal sw_int_valid, intr, final_halted : std_logic := '0';
    signal sw_int_seq_pc : std_logic_vector(11 downto 0) := (others => '0');
    signal stages_empty, fetch_idle, partial_header, w1_outstanding : std_logic := '1';
    signal boot_pc_load, packet_fire, pred_taken, recovery_valid : std_logic := '0';
    signal boot_pc, candidate_seq_pc, pred_pc, recovery_pc : std_logic_vector(11 downto 0) := (others => '0');
    signal int_write_req, int_read_req, int_busy, irq_drain, irq_allow_w2 : std_logic;
    signal irq_pending, int_load_pc, sw_int_consume : std_logic;
    signal int_write_accepted, int_read_accepted, int_resp_valid : std_logic;
    signal int_resp_data : std_logic_vector(31 downto 0) := (others => '0');
    signal int_write_count, int_read_count : integer := 0;

    signal if_id_valid, if_id_use_a, if_id_use_b : std_logic := '0';
    signal id_is_serializing, id_is_swap, swap_phase, id_micro_ready : std_logic := '0';
    signal if_id_rsrc1, if_id_rsrc2 : std_logic_vector(2 downto 0) := (others => '0');
    signal id_ex1_valid, id_ex1_regwrite, id_ex1_is_mem_read, id_ex1_io_read, id_ex1_is_serializing : std_logic := '0';
    signal id_ex1_rd : std_logic_vector(2 downto 0) := (others => '0');
    signal ex1_ex2_valid, ex1_ex2_regwrite, ex1_ex2_is_mem_read, ex1_ex2_io_read, ex1_ex2_is_serializing : std_logic := '0';
    signal ex1_ex2_rd : std_logic_vector(2 downto 0) := (others => '0');
    signal ex2_mem_valid, ex2_mem_regwrite, ex2_mem_is_mem_read, ex2_mem_io_read, ex2_mem_result_ready, ex2_mem_is_serializing : std_logic := '0';
    signal ex2_mem_rd : std_logic_vector(2 downto 0) := (others => '0');
    signal hazard_mem_stall, hazard_int_busy, stop_if : std_logic := '0';
    signal wb_return_commit, mem_int_recovery, ex2_branch_recovery, if_predicted_redirect : std_logic := '0';
    signal if_id_advance, id_ex1_advance, ex1_ex2_advance, ex2_mem_advance, mem_wb_advance : std_logic;
    signal if_id_flush, id_ex1_flush, ex1_ex2_flush, ex2_mem_flush, mem_wb_flush, fetch_flush : std_logic;
    signal id_micro_fire, id_consumes, id_insert_bubble, hazard_stall : std_logic;

    signal probe_mem_valid, probe_mem_advance, probe_is_mem_read : std_logic := '0';
    signal probe_data_read_req, probe_mem_data_stall, probe_mem_done : std_logic;
    signal probe_read_accepted : std_logic;
    signal probe_resp_valid : std_logic := '0';
    signal probe_resp_owner : std_logic_vector(1 downto 0) := "00";
    signal probe_resp_addr : std_logic_vector(11 downto 0) := x"123";
    signal probe_resp_data : std_logic_vector(31 downto 0) := (others => '0');
    signal probe_ld_data : std_logic_vector(31 downto 0);

begin
    watchdog : process
    begin
        wait until test_done = '1' for 100 us;
        assert test_done = '1'
            report "Watchdog: Member 4 regression did not finish" severity failure;
        wait;
    end process;

    clk_process : process
    begin
        while test_done = '0' loop
            clk <= '0'; wait for 10 ns;
            clk <= '1'; wait for 10 ns;
        end loop;
        wait;
    end process;

    data_read_accepted <= data_read_req;
    write_accepted <= data_write_req;
    int_stack_active <= int_active;
    int_write_accepted <= int_write_req;
    int_read_accepted <= int_read_req;

    process (int_write_req, int_read_req, mem_addr_sel, mem_wdata_sel)
    begin
        mem_addr_select <= '0' & mem_addr_sel;
        mem_wdata_select <= '0' & mem_wdata_sel;
        if int_write_req = '1' then
            mem_addr_select <= "01";
            mem_wdata_select <= "10";
        elsif int_read_req = '1' then
            mem_addr_select <= "10";
        end if;
    end process;

    u_input : entity work.input_interface(rtl)
        port map (
            clk => clk, reset => reset, ex1_valid => ex1_valid,
            io_read => ex1_io_read, ex1_older_kill => ex1_older_kill,
            ex1_advance => ex1_advance, in_port => in_port,
            input_data => input_data
        );

    u_output : entity work.output_interface(rtl)
        port map (
            clk => clk, reset => reset, mem_valid => out_valid,
            io_write => out_io_write, older_kill => out_older_kill,
            mem_advance => out_advance, st_data => out_st_data,
            out_port => out_port
        );

    u_data : entity work.data_access_control(rtl)
        port map (
            clk => clk, reset => reset, mem_valid => mem_valid,
            mem_advance => mem_advance, older_kill => older_kill,
            int_active => int_active, is_mem_read => is_mem_read,
            is_mem_write => is_mem_write, data_addr => mem_addr,
            data_wdata => mem_wdata, sp_we => sp_we,
            data_read_accepted => data_read_accepted,
            write_accepted => write_accepted,
            data_resp_valid => data_resp_valid, data_resp_addr => data_resp_addr,
            data_resp_data => data_resp_data, data_read_req => data_read_req,
            data_write_req => data_write_req, mem_data_stall => mem_data_stall,
            mem_load_data => mem_load_data, pipe_sp_commit => pipe_sp_commit
        );

   u_stack : entity work.stack_control(rtl)
    port map (
        CLK               => clk,
        Reset             => reset,
        INT_MEM_Active    => int_stack_active,
        EX2_MEM_Valid     => mem_valid,
        SP_WE_DAI         => sp_we,
        SP_Addr_Sel_DAI   => sp_addr_sel,
        SP_Update_Sel_DAI => sp_update_sel,
        SP_CommitDAI      => pipe_sp_commit,
        INT_PUSH_FRAME    => int_write_req,
        SP_WE_INT         => int_sp_we,
        SP_Addr_Sel_INT   => int_sp_addr_sel,
        SP_Update_Sel_INT => int_sp_update_sel,
        SP_CommitINT      => int_sp_commit,
        SP_Current        => sp_value,
        SP_Mem_addr       => sp_mem_addr
    );

    u_frame : entity work.frame_vector_path(rtl)
        port map (
            saved_ccr => saved_ccr, saved_return_pc => saved_return_pc,
            int_idx => int_index_saved, vector_select => vector_select,
            l_s_addr => mem_l_s_addr, sp_mem_addr => sp_mem_addr,
            mem_addr_select => mem_addr_select, st_data => st_data,
            seq_pc => sw_int_seq_pc, int_frame => int_frame,
            vector_addr => vector_addr, mem_addr => mem_addr,
            mem_wdata_select => mem_wdata_select, mem_wdata => mem_wdata,
            ram_read_data => mem_load_data, rti_pc => rti_pc, rti_ccr => rti_ccr
        );

    u_interrupts : entity work.interrupt_controller(rtl)
    port map (
        clk                    => clk,
        reset                  => reset,
        older_kill             => older_kill,
        sw_int_valid           => sw_int_valid,
        sw_int_seq_pc          => sw_int_seq_pc,
        sw_int_idx             => int_index,
        current_ccr            => current_ccr,
        intr                   => intr,
        final_halted           => final_halted,
        stages_empty           => stages_empty,
        fetch_idle             => fetch_idle,
        partial_header         => partial_header,
        w1_outstanding         => w1_outstanding,
        boot_pc_load           => boot_pc_load,
        boot_pc                => boot_pc,
        packet_fire            => packet_fire,
        candidate_seq_pc       => candidate_seq_pc,
        candidate_pred_taken   => pred_taken,
        candidate_pred_pc      => pred_pc,
        older_recovery_valid   => recovery_valid,
        older_recovery_pc      => recovery_pc,
        int_write_accepted     => int_write_accepted,
        int_read_accepted      => int_read_accepted,
        int_resp_valid         => int_resp_valid,
        int_resp_data          => int_resp_data,
        int_busy               => int_busy,
        int_active             => int_active,
        irq_drain              => irq_drain,
        irq_allow_w2           => irq_allow_w2,
        int_write_req          => int_write_req,
        int_read_req           => int_read_req,
        int_sp_we              => int_sp_we,
        int_sp_addr_sel        => int_sp_addr_sel,
        int_sp_update_sel      => int_sp_update_sel,
        int_sp_commit          => int_sp_commit,
        int_vector_select      => vector_select,
        int_idx_saved          => int_index_saved,
        saved_return_pc        => saved_return_pc,
        saved_ccr              => saved_ccr,
        int_load_pc            => int_load_pc,
        int_load_pc_value      => int_load_pc_value,
        sw_int_consume         => sw_int_consume,
        drain_resume_pc        => irq_resume_pc,
        irq_pending            => irq_pending
    );

    u_hazard : entity work.hazard_control(rtl)
        generic map (g_in_forward_from_ex1_ex2 => false)
        port map (
            if_id_valid => if_id_valid, if_id_rsrc1 => if_id_rsrc1,
            if_id_rsrc2 => if_id_rsrc2, if_id_use_a => if_id_use_a,
            if_id_use_b => if_id_use_b, id_is_serializing => id_is_serializing,
            id_is_swap => id_is_swap, swap_phase => swap_phase,
            id_micro_ready => id_micro_ready,
            id_ex1_valid => id_ex1_valid, id_ex1_rd => id_ex1_rd,
            id_ex1_regwrite => id_ex1_regwrite,
            id_ex1_is_mem_read => id_ex1_is_mem_read,
            id_ex1_io_read => id_ex1_io_read,
            id_ex1_is_serializing => id_ex1_is_serializing,
            ex1_ex2_valid => ex1_ex2_valid, ex1_ex2_rd => ex1_ex2_rd,
            ex1_ex2_regwrite => ex1_ex2_regwrite,
            ex1_ex2_is_mem_read => ex1_ex2_is_mem_read,
            ex1_ex2_io_read => ex1_ex2_io_read,
            ex1_ex2_is_serializing => ex1_ex2_is_serializing,
            ex2_mem_valid => ex2_mem_valid, ex2_mem_rd => ex2_mem_rd,
            ex2_mem_regwrite => ex2_mem_regwrite,
            ex2_mem_is_mem_read => ex2_mem_is_mem_read,
            ex2_mem_io_read => ex2_mem_io_read,
            ex2_mem_result_ready => ex2_mem_result_ready,
            ex2_mem_is_serializing => ex2_mem_is_serializing,
            mem_data_stall => hazard_mem_stall, int_busy => hazard_int_busy,
            stop_if => stop_if, wb_return_commit => wb_return_commit,
            mem_int_recovery => mem_int_recovery,
            ex2_branch_recovery => ex2_branch_recovery,
            if_predicted_redirect => if_predicted_redirect,
            if_id_advance => if_id_advance, id_ex1_advance => id_ex1_advance,
            ex1_ex2_advance => ex1_ex2_advance,
            ex2_mem_advance => ex2_mem_advance,
            mem_wb_advance => mem_wb_advance, if_id_flush => if_id_flush,
            id_ex1_flush => id_ex1_flush, ex1_ex2_flush => ex1_ex2_flush,
            ex2_mem_flush => ex2_mem_flush, mem_wb_flush => mem_wb_flush,
            fetch_flush => fetch_flush, id_micro_fire => id_micro_fire,
            id_consumes => id_consumes, id_insert_bubble => id_insert_bubble,
            hazard_stall => hazard_stall
        );

    -- Exercise the team's unified response boundary through the MEM wrapper.
    probe_read_accepted <= probe_data_read_req;
    u_mem_stage_contract : entity work.mem_stage(structural)
        port map (
            clk => clk, reset => reset, mem_valid => probe_mem_valid,
            mem_advance => probe_mem_advance, older_kill => '0',
            l_s_addr => x"123", alu_result => (others => '0'),
            st_data => (others => '0'), seq_pc => (others => '0'),
            int_idx => '0', rd => "000", is_mem_read => probe_is_mem_read,
            is_mem_write => '0', io_read => '0', io_write => '0',
            mem_addr_sel => '0', mem_wdata_sel => '0', sp_we => '0',
            sp_addr_sel => '0', sp_update_sel => "00", is_int => '0',
            is_ret_rti => '0', is_rti => '0', is_hlt => '0',
            regwrite => '1', memtoreg => '1', ex2_mem_input_data => (others => '0'),
            current_ccr => (others => '0'), intr => '0', final_halted => '0',
            data_read_accepted => probe_read_accepted, write_accepted => '0',
            resp_valid => probe_resp_valid, resp_owner => probe_resp_owner,
            resp_addr => probe_resp_addr, resp_data => probe_resp_data,
            int_write_accepted => '0', int_read_accepted => '0',
            stages_empty => '1', fetch_idle => '1', partial_header => '0',
            w1_outstanding => '0', boot_pc_load => '0', boot_pc => (others => '0'),
            packet_fire => '0', candidate_seq_pc => (others => '0'),
            pred_taken => '0', pred_pc => (others => '0'),
            recovery_valid => '0', recovery_pc => (others => '0'),
            data_read_req => probe_data_read_req, data_write_req => open,
            data_addr => open, data_wdata => open, int_read_req => open,
            int_write_req => open, int_addr => open, int_wdata => open,
            int_busy => open, int_active => open, irq_drain => open,
            irq_allow_w2 => open, irq_pending => open, irq_resume_pc => open,
            int_recovery_valid => open, int_recovery_pc => open,
            sw_int_consume => open, sp_value => open, out_port => open,
            mem_data_stall => probe_mem_data_stall, mem_stall => open,
            mem_done => probe_mem_done, mem_load_data => open,
            ld_data => probe_ld_data, rti_pc => open, rti_ccr => open,
            wb_alu_result => open, wb_rd => open, wb_regwrite => open,
            wb_memtoreg => open, wb_is_ret_rti => open, wb_is_rti => open,
            wb_is_hlt => open, wb_valid => open
        );

    process (clk)
        variable address_index : natural range 0 to 4095;
    begin
        if rising_edge(clk) then
            if reset = '1' then
                data_resp_valid <= '0';
                int_resp_valid <= '0';
                data_resp_addr <= (others => '0');
                data_resp_data <= (others => '0');
                int_resp_data <= (others => '0');
                data_write_count <= 0;
                data_read_count <= 0;
                int_write_count <= 0;
                int_read_count <= 0;
                ram(1) <= x"00000a01";
                ram(2) <= x"00000123";
                ram(3) <= x"00000456";
                ram(12) <= x"deadbeef";
            else
                assert not (data_read_accepted = '1' and int_read_accepted = '1')
                    report "Arbiter allowed simultaneous Data and INT reads" severity failure;
                assert not (write_accepted = '1' and int_write_accepted = '1')
                    report "Arbiter allowed simultaneous Data and INT writes" severity failure;
                data_resp_valid <= data_read_accepted;
                int_resp_valid <= int_read_accepted;
                if data_read_accepted = '1' then
                    address_index := to_integer(unsigned(mem_addr));
                    data_resp_addr <= mem_addr;
                    data_resp_data <= ram(address_index);
                    data_read_count <= data_read_count + 1;
                end if;
                if int_read_accepted = '1' then
                    address_index := to_integer(unsigned(mem_addr));
                    int_resp_data <= ram(address_index);
                    int_read_count <= int_read_count + 1;
                end if;
                if write_accepted = '1' then
                    address_index := to_integer(unsigned(mem_addr));
                    ram(address_index) <= mem_wdata;
                    data_write_count <= data_write_count + 1;
                end if;
                if int_write_accepted = '1' then
                    address_index := to_integer(unsigned(mem_addr));
                    ram(address_index) <= mem_wdata;
                    int_write_count <= int_write_count + 1;
                end if;
            end if;
        end if;
    end process;

    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                pipe_commit_count <= 0;
            elsif pipe_sp_commit = '1' then
                pipe_commit_count <= pipe_commit_count + 1;
            end if;
        end if;
    end process;

    stimulus : process
        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure retire_mem is
        begin
            mem_advance <= '1';
            tick;
            mem_advance <= '0';
            mem_valid <= '0';
            is_mem_read <= '0';
            is_mem_write <= '0';
            sp_we <= '0';
            sp_update_sel <= "00";
            tick;
        end procedure;

        procedure check_serializing_op(constant op_name : in string) is
        begin
            id_is_serializing <= '1';
            id_ex1_valid <= '1';
            wait for 1 ns;
            assert hazard_stall = '1' and id_micro_fire = '0'
                report op_name & " passed older work" severity failure;
            id_ex1_valid <= '0';
            id_is_serializing <= '0';
            wait for 1 ns;
        end procedure;

        procedure run_sw_int(
            constant idx : in std_logic;
            constant return_pc : in std_logic_vector(11 downto 0);
            constant flags : in std_logic_vector(3 downto 0);
            constant expected_vector : in std_logic_vector(11 downto 0)
        ) is
        begin
            int_index <= idx;
            sw_int_seq_pc <= return_pc;
            current_ccr <= flags;
            sw_int_valid <= '1';
            wait for 1 ns;
            assert int_active = '1' report "Software INT did not claim controller" severity failure;
            tick;
            sw_int_valid <= '0';
            assert int_write_req = '1' report "Software INT omitted frame write" severity failure;
            assert int_frame = x"0000" & flags & return_pc
                report "Software INT frame packing mismatch" severity failure;
            tick;
            assert sp_value = x"00000ffe"
                report "INT frame write did not decrement SP once; SP=" &
                       integer'image(to_integer(unsigned(sp_value))) &
                       " commit=" & std_logic'image(int_sp_commit) &
                       " accepted=" & std_logic'image(int_write_accepted)
                severity failure;
            assert int_read_req = '1' report "Software INT omitted vector read" severity failure;
            if idx = '0' then
                assert vector_addr = x"002"
                    report "Software INT 0 selected wrong vector address" severity failure;
            else
                assert vector_addr = x"003"
                    report "Software INT 1 selected wrong vector address" severity failure;
            end if;
            tick;
            tick;
            assert int_load_pc = '1' report "Software INT did not complete on owned vector response" severity failure;
            assert int_load_pc_value = expected_vector report "Software INT loaded wrong vector PC" severity failure;
            assert sw_int_consume = '1' report "Completed software INT was not consumed" severity failure;
            tick;
            assert int_busy = '0' and sw_int_consume = '0'
                report "Software INT completion repeated" severity failure;
        end procedure;

        variable old_count : integer;
    begin
        reset <= '1';
        tick;
        reset <= '0';
        tick;
        assert sp_value = x"00000fff" report "SP reset value is not 4095" severity failure;
        assert out_port = x"00000000" report "OUT_PORT reset value is not zero" severity failure;

        -- Option B IN samples in EX1 and freezes while EX1 is held.
        ex1_valid <= '1'; ex1_io_read <= '1'; ex1_advance <= '0';
        in_port <= x"11112222";
        wait for 1 ns;
        assert input_data = x"11112222" report "IN did not pass through on its sample cycle" severity failure;
        tick;
        in_port <= x"aaaabbbb";
        wait for 1 ns;
        assert input_data = x"11112222" report "IN sample changed during EX1 hold" severity failure;
        tick;
        assert input_data = x"11112222" report "Held IN resampled external input" severity failure;
        ex1_advance <= '1';
        tick;
        ex1_valid <= '0'; ex1_io_read <= '0'; ex1_advance <= '0';

        -- A wrong-path IN may leave arbitrary data on the internal payload
        -- bus; valid/kill must prevent it from reaching an architectural sink.
        ex1_valid <= '1'; ex1_io_read <= '1'; ex1_older_kill <= '1';
        in_port <= x"feedface";
        wait for 1 ns;
        assert input_data = x"feedface"
            report "Unguarded IN payload did not follow the external sample" severity failure;
        tick;
        ex1_valid <= '0'; ex1_io_read <= '0'; ex1_older_kill <= '0';
        wait for 1 ns;
        assert input_data = x"feedface"
            report "Invalid internal payload unexpectedly changed" severity failure;

        -- OUT writes once while held and ignores a wrong-path OUT.
        out_valid <= '1'; out_io_write <= '1'; out_advance <= '0';
        out_st_data <= x"1234abcd";
        tick;
        out_st_data <= x"deadbeef";
        tick;
        assert out_port = x"1234abcd" report "Held OUT retriggered" severity failure;
        out_older_kill <= '1'; out_st_data <= x"55667788";
        tick;
        assert out_port = x"1234abcd" report "Older kill did not suppress OUT" severity failure;
        out_valid <= '0'; out_io_write <= '0'; out_older_kill <= '0'; out_advance <= '1';
        tick;
        out_advance <= '0';
        out_valid <= '1'; out_io_write <= '1'; out_older_kill <= '1';
        out_st_data <= x"cafebabe";
        tick;
        assert out_port = x"1234abcd"
            report "Older_Kill did not suppress a fresh wrong-path OUT" severity failure;
        out_valid <= '0'; out_io_write <= '0'; out_older_kill <= '0';
        tick;

        -- LDD: one accepted read, one-cycle synchronous response, no SP effect.
        mem_valid <= '1'; mem_advance <= '0'; is_mem_read <= '1';
        mem_l_s_addr <= x"00c"; mem_addr_sel <= '0'; sp_we <= '0';
        old_count := data_read_count;
        tick;
        assert data_read_count = old_count + 1 report "LDD read was not accepted once" severity failure;
        assert data_read_req = '0' report "LDD replayed while its response was pending" severity failure;
        tick;
        assert mem_load_data = x"deadbeef" report "LDD did not capture registered RAM data" severity failure;
        assert mem_data_stall = '0' report "LDD did not complete on its matching response" severity failure;
        assert sp_value = x"00000fff" report "LDD changed SP" severity failure;
        assert data_read_req = '0' report "LDD replayed a completed read" severity failure;
        retire_mem;

        -- STD completes on Write_Accepted and must not touch SP.
        mem_valid <= '1'; is_mem_write <= '1'; is_mem_read <= '0';
        mem_l_s_addr <= x"020"; mem_addr_sel <= '0'; st_data <= x"a5a55a5a";
        old_count := data_write_count;
        tick;
        assert data_write_count = old_count + 1 report "STD write acceptance missing" severity failure;
        assert mem_data_stall = '0' report "STD did not complete on Write_Accepted" severity failure;
        tick;
        assert data_write_count = old_count + 1 report "Held STD wrote more than once" severity failure;
        assert sp_value = x"00000fff" report "STD changed SP" severity failure;
        retire_mem;

        -- PUSH writes M[SP], then decrements exactly once.
        mem_valid <= '1'; is_mem_write <= '1'; mem_addr_sel <= '1';
        sp_addr_sel <= '0'; sp_update_sel <= "10"; sp_we <= '1';
        st_data <= x"cafef00d";
        old_count := data_write_count;
        tick;
        assert data_write_count = old_count + 1 report "PUSH write was not accepted" severity failure;
        assert mem_data_stall = '0' report "PUSH did not complete on Write_Accepted" severity failure;
        assert sp_value = x"00000ffe" report "PUSH did not decrement SP once" severity failure;
        tick;
        assert data_write_count = old_count + 1 and sp_value = x"00000ffe"
            report "Held PUSH replayed write or SP update" severity failure;
        retire_mem;

        -- POP reads M[SP+1], captures data once, then increments SP.
        mem_valid <= '1'; is_mem_read <= '1'; is_mem_write <= '0';
        sp_addr_sel <= '1'; sp_update_sel <= "01"; sp_we <= '1';
        wait for 1 ns;
        assert sp_value = x"00000ffe" report "POP pre-read SP wrong" severity failure;
        assert sp_mem_addr = x"fff" report "POP SP+1 address wrong" severity failure;
        assert mem_addr = x"fff" report "POP RAM address wrong" severity failure;
        old_count := data_read_count;
        tick;
        assert data_read_count = old_count + 1 report "POP read was not accepted" severity failure;
        assert data_read_req = '0' report "POP replayed while its response was pending" severity failure;
        tick;
        assert mem_load_data = x"cafef00d" report "POP read wrong stack word" severity failure;
        assert mem_data_stall = '0' report "POP did not complete on its matching response" severity failure;
        assert sp_value = x"00000fff" report "POP did not increment SP once" severity failure;
        tick;
        assert data_read_count = old_count + 1 and sp_value = x"00000fff"
            report "Held POP replayed read or SP update" severity failure;
        retire_mem;

        -- CALL uses SP, decrements after accepted write, and stores Seq_PC.
        mem_valid <= '1'; is_mem_write <= '1'; is_mem_read <= '0';
        mem_addr_sel <= '1'; mem_wdata_sel <= '1'; sp_addr_sel <= '0';
        sp_update_sel <= "10"; sp_we <= '1'; sw_int_seq_pc <= x"abc";
        old_count := data_write_count;
        tick;
        assert data_write_count = old_count + 1 report "CALL write was not accepted" severity failure;
        assert mem_data_stall = '0' report "CALL did not complete on Write_Accepted" severity failure;
        assert ram(4095) = x"00000abc" report "CALL did not store zero-extended Seq_PC" severity failure;
        assert sp_value = x"00000ffe" report "CALL did not decrement SP once" severity failure;
        retire_mem;

        -- RET reads SP+1 and increments exactly once.
        mem_valid <= '1'; is_mem_read <= '1'; is_mem_write <= '0';
        mem_addr_sel <= '1'; sp_addr_sel <= '1'; sp_update_sel <= "01"; sp_we <= '1';
        old_count := data_read_count;
        tick;
        assert data_read_count = old_count + 1 report "RET read was not accepted" severity failure;
        assert data_read_req = '0' report "RET replayed while its response was pending" severity failure;
        tick;
        assert mem_load_data = x"00000abc" report "RET returned wrong call address" severity failure;
        assert mem_data_stall = '0' report "RET did not complete on its matching response" severity failure;
        assert sp_value = x"00000fff" report "RET did not increment SP once" severity failure;
        retire_mem;

        -- Software INT 0/1: packed frames, vectors 2/3, one-shot completion.
        run_sw_int('0', x"0c9", "0101", x"123");
        -- RTI pops the frame produced by INT 0 and restores PC/CCR bits.
        mem_valid <= '1'; is_mem_read <= '1'; is_mem_write <= '0';
        mem_addr_sel <= '1'; sp_addr_sel <= '1'; sp_update_sel <= "01"; sp_we <= '1';
        old_count := data_read_count;
        tick;
        assert data_read_count = old_count + 1 and data_read_req = '0'
            report "RTI replayed while its frame response was pending" severity failure;
        tick;
        assert data_read_count = old_count + 1 and mem_data_stall = '0'
            report "RTI did not complete on its matching frame response" severity failure;
        assert rti_pc = x"0c9" report "RTI did not restore saved PC" severity failure;
        assert rti_ccr = "0101" and rti_ccr(3) = '0'
            report "RTI CCR restore/reserved bit mismatch" severity failure;
        assert sp_value = x"00000fff" report "RTI did not increment SP once" severity failure;
        retire_mem;
        run_sw_int('1', x"234", "0011", x"456");

        -- IRQ fence admits the already-started W2, updates the resume frontier,
        -- then vectors through M[1].
        current_ccr <= "0111";
        partial_header <= '1'; w1_outstanding <= '1'; fetch_idle <= '0'; stages_empty <= '0';
        intr <= '1';
        tick; tick; tick;
        assert irq_drain = '1' and irq_allow_w2 = '1'
            report "IRQ admission fence blocked required W2 or failed to assert" severity failure;
        assert int_active = '0' report "IRQ claimed RAM before drain completed" severity failure;
        packet_fire <= '1'; pred_taken <= '1'; pred_pc <= x"240";
        tick;
        packet_fire <= '0'; pred_taken <= '0';
        assert irq_resume_pc = x"240" report "IRQ drain frontier ignored admitted predicted target" severity failure;
        partial_header <= '0'; w1_outstanding <= '0'; fetch_idle <= '1'; stages_empty <= '1';
        tick;
        assert int_active = '1' report "IRQ did not acquire controller after drain" severity failure;
        assert int_write_req = '1' and int_frame = x"00007240"
            report "IRQ did not push resume PC/CCR frame" severity failure;
        tick;
        assert int_read_req = '1' and vector_addr = x"001"
            report "IRQ did not select vector 1" severity failure;
        tick;
        tick;
        assert int_load_pc = '1' and int_load_pc_value = x"a01"
            report "IRQ did not load owned vector response" severity failure;
        assert sw_int_consume = '0' report "Hardware IRQ consumed a software INT" severity failure;
        tick;
        intr <= '0';
        tick; tick;
        assert irq_pending = '0' and int_write_req = '0'
            report "Held INTR caused repeated IRQ service" severity failure;

        -- RTI from the IRQ frame; the reserved CCR bit is always forced low.
        mem_valid <= '1'; is_mem_read <= '1'; is_mem_write <= '0';
        mem_addr_sel <= '1'; sp_addr_sel <= '1'; sp_update_sel <= "01"; sp_we <= '1';
        old_count := data_read_count;
        tick;
        assert data_read_count = old_count + 1 and data_read_req = '0'
            report "IRQ RTI replayed while its frame response was pending" severity failure;
        tick;
        assert data_read_count = old_count + 1 and mem_data_stall = '0'
            report "IRQ RTI did not complete on its matching frame response" severity failure;
        assert rti_pc = x"240" and rti_ccr = "0111" and rti_ccr(3) = '0'
            report "RTI after IRQ restored incorrect PC/CCR" severity failure;
        assert sp_value = x"00000ffe"
            report "Nested RTI after IRQ did not increment SP once" severity failure;
        retire_mem;

        -- Hazard cases: load-use/R0, SWAP micro-fire vs consume, serialization,
        -- and strict WB > MEM > EX2 > IF recovery/flush priority.
        if_id_valid <= '1'; if_id_use_a <= '1'; if_id_rsrc1 <= "000";
        id_micro_ready <= '1'; id_ex1_valid <= '1'; id_ex1_regwrite <= '1';
        id_ex1_is_mem_read <= '1'; id_ex1_rd <= "000";
        wait for 1 ns;
        assert hazard_stall = '1' and id_insert_bubble = '1'
            report "RAW load-use on R0 did not stall/insert bubble" severity failure;
        assert id_micro_fire = '0' and if_id_advance = '0'
            report "Dependent ID instruction issued while load was unready" severity failure;
        id_ex1_valid <= '0'; id_ex1_regwrite <= '0'; id_ex1_is_mem_read <= '0';
        id_is_swap <= '1'; swap_phase <= '0';
        wait for 1 ns;
        assert id_micro_fire = '1' and id_consumes = '0'
            report "SWAP phase 0 did not issue without consuming IF/ID" severity failure;
        assert if_id_advance = '0'
            report "SWAP phase 0 did not hold IF/ID" severity failure;
        swap_phase <= '1'; wait for 1 ns;
        assert id_micro_fire = '1' and id_consumes = '1'
            report "SWAP phase 1 did not consume the instruction" severity failure;
        assert if_id_advance = '1'
            report "SWAP phase 1 failed to release IF/ID" severity failure;
        id_is_swap <= '0'; swap_phase <= '0';

        id_is_serializing <= '1'; id_ex1_valid <= '1';
        wait for 1 ns;
        assert hazard_stall = '1' and id_micro_fire = '0'
            report "Serializing instruction passed older work" severity failure;
        id_ex1_valid <= '0'; id_is_serializing <= '0';
        id_ex1_is_serializing <= '1'; id_ex1_valid <= '1';
        wait for 1 ns;
        assert hazard_stall = '1' report "Younger instruction passed older serializing op" severity failure;
        id_ex1_valid <= '0'; id_ex1_is_serializing <= '0';

        -- Each op is represented by the serializing decode bit at this boundary.
        check_serializing_op("RET");
        check_serializing_op("RTI");
        check_serializing_op("INT");
        check_serializing_op("HLT");

        wb_return_commit <= '1'; mem_int_recovery <= '1';
        ex2_branch_recovery <= '1'; if_predicted_redirect <= '1';
        wait for 1 ns;
        assert if_id_flush = '1' and id_ex1_flush = '1'
            report "WB return did not win recovery priority" severity failure;
        assert ex1_ex2_flush = '1' and ex2_mem_flush = '1' and mem_wb_flush = '0'
            report "WB return flush mask incorrect" severity failure;
        wb_return_commit <= '0';
        wait for 1 ns;
        assert if_id_flush = '1' and ex1_ex2_flush = '1' and ex2_mem_flush = '0'
            report "MEM INT did not outrank EX2 branch" severity failure;
        mem_int_recovery <= '0';
        wait for 1 ns;
        assert if_id_flush = '1' and id_ex1_flush = '1' and ex1_ex2_flush = '0'
            report "EX2 branch flush killed its own stage" severity failure;
        ex2_branch_recovery <= '0';
        wait for 1 ns;
        assert fetch_flush = '1' and if_id_flush = '0'
            report "IF prediction redirect incorrectly flushed admitted IF/ID" severity failure;
        if_predicted_redirect <= '0'; if_id_valid <= '0';

        assert data_read_count >= 5 report "Expected memory reads were not observed" severity failure;
        assert int_read_count = 3 report "Expected INT/IRQ vector reads were not observed" severity failure;
        assert int_write_count = 3 report "Expected INT/IRQ frames were not written once each" severity failure;
        report "PASS: Option B Member 4 self-checking regression" severity note;
        test_done <= '1';
        wait;
    end process;

    wrapper_response_probe : process
    begin
        wait until reset = '0';
        wait for 1 ns;
        probe_mem_valid <= '1';
        probe_is_mem_read <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        assert probe_data_read_req = '0' and probe_mem_data_stall = '1'
            report "MEM wrapper did not retain the accepted read as pending" severity failure;

        -- An otherwise matching FETCH response must not complete a Data load.
        probe_resp_valid <= '1';
        probe_resp_owner <= "01";
        probe_resp_data <= x"11112222";
        wait until rising_edge(clk);
        wait for 1 ns;
        assert probe_mem_data_stall = '1' and probe_data_read_req = '0'
            report "MEM wrapper accepted a FETCH-owned response as Data" severity failure;

        probe_resp_owner <= "10";
        probe_resp_data <= x"98765432";
        wait until rising_edge(clk);
        wait for 1 ns;
        assert probe_mem_data_stall = '0' and probe_mem_done = '1'
            report "MEM wrapper did not complete on its DATA-owned response" severity failure;
        assert probe_ld_data = x"98765432"
            report "MEM wrapper returned the wrong DATA-owned response" severity failure;
        probe_resp_valid <= '0';
        probe_mem_advance <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        probe_mem_valid <= '0';
        probe_is_mem_read <= '0';
        probe_mem_advance <= '0';
        wait;
    end process;
end architecture test;
