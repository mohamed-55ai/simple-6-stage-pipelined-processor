library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

-- Self-checking testbench: WB selection/one-shot events/retention,
-- central recovery priority, early/final halt.
-- Local coverage of V37 (RET target/one-shot), V38, V39, V40, V49.
-- V37..V40/V49 also need the real Fetch/EX/MEM modules for the FULL system
-- scenario; this file proves the Member-2 side of each contract.
entity tb_writeback_halt is
end entity tb_writeback_halt;

architecture sim of tb_writeback_halt is
    constant T : time := 10 ns;
    constant Z32   : word_t := (others => '0');
    constant ONE32 : word_t := (0 => '1', others => '0');
    signal clk  : std_logic := '0';
    signal done : boolean := false;

    -- wb_stage
    signal reset, flush, load, kill_wb : std_logic := '0';
    signal wb_in, wb_q : mem_wb_t := MEM_WB_BUBBLE;
    signal committed, wb_commit, rf_we, fwd_valid, ret_ev, rti_ev, hlt_ev : std_logic;
    signal wb_data : word_t;
    signal wb_rd : reg_id_t;
    signal ret_pc : addr_t;
    signal rti_flags : ccr_t;

    -- recovery_select
    signal rs_reset, wb_v, mem_v, ex2_v : std_logic := '0';
    signal wb_t, mem_t, ex2_t : addr_t := (others => '0');
    signal rec_v, mem_sup, ex2_sup : std_logic;
    signal rec_t : addr_t;
    signal rec_s : rec_src_t;

    -- halt_control
    signal h_reset, h_valid, h_hlt, h_kill, h_wbhlt : std_logic := '0';
    signal stop_if, early, final : std_logic;

    function rec(alu, ld : word_t; rd : natural; rw, m2r, rr, rti, hlt, v : std_logic)
        return mem_wb_t is
    begin
        return (data => select_wb_data(alu, ld, m2r, rr),
                rd => std_logic_vector(to_unsigned(rd, 3)),
                reg_write => rw, is_ret_rti => rr,
                is_rti => rti, is_hlt => hlt, valid => v);
    end function;
begin
    clk <= not clk after T/2 when not done else '0';

    u_wb : entity work.wb_stage
        port map (clk => clk, reset => reset, flush => flush, load => load,
            kill_wb => kill_wb, mem_wb_in => wb_in, mem_wb_q => wb_q,
            committed => committed, wb_data => wb_data, wb_rd => wb_rd,
            wb_commit => wb_commit, rf_we => rf_we, wb_fwd_valid => fwd_valid,
            ret_event => ret_ev, ret_pc => ret_pc, rti_event => rti_ev,
            rti_flags => rti_flags, hlt_event => hlt_ev);

    u_rs : entity work.recovery_select
        port map (reset => rs_reset, wb_rec_valid => wb_v, wb_rec_target => wb_t,
            mem_rec_valid => mem_v, mem_rec_target => mem_t,
            ex2_rec_valid => ex2_v, ex2_rec_target => ex2_t,
            rec_valid => rec_v, rec_target => rec_t, rec_src => rec_s,
            mem_suppressed => mem_sup, ex2_suppressed => ex2_sup);

    u_h : entity work.halt_control
        port map (clk => clk, reset => h_reset, ifid_valid => h_valid,
            id_is_hlt => h_hlt, older_kill => h_kill, wb_hlt_event => h_wbhlt,
            stop_if => stop_if, early_halted => early, final_halted => final);

    main : process
        variable errs : natural := 0;
        variable n_rf, n_ret, n_rti, n_hlt, n_commit : natural;

        procedure chk(c : boolean; msg : string) is
        begin
            if not c then
                errs := errs + 1;
                report "FAIL: " & msg severity error;
            end if;
        end procedure;

        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure count_events is
        begin
            if rf_we = '1' then n_rf := n_rf + 1; end if;
            if ret_ev = '1' then n_ret := n_ret + 1; end if;
            if rti_ev = '1' then n_rti := n_rti + 1; end if;
            if hlt_ev = '1' then n_hlt := n_hlt + 1; end if;
            if wb_commit = '1' then n_commit := n_commit + 1; end if;
        end procedure;

        -- load one occupant, then hold it for 'cycles' extra clocks, counting events
        procedure run_occupant(r : mem_wb_t; cycles : natural) is
        begin
            n_rf := 0; n_ret := 0; n_rti := 0; n_hlt := 0; n_commit := 0;
            wb_in <= r; load <= '1'; tick; load <= '0';
            count_events;
            for i in 1 to cycles loop
                tick; count_events;
            end loop;
        end procedure;
    begin
        reset <= '1'; rs_reset <= '0'; h_reset <= '1'; tick; tick;
        reset <= '0'; h_reset <= '0'; tick;
        chk(rf_we = '0' and wb_commit = '0' and fwd_valid = '0', "idle after reset: no events");

        ----------------------------------------------------------------
        -- WB selection (MemtoReg 0 = ALU, 1 = LD)
        ----------------------------------------------------------------
        run_occupant(rec(x"0000AAAA", x"0000BBBB", 3, '1', '0', '0', '0', '0', '1'), 0);
        chk(wb_data = x"0000AAAA" and wb_rd = "011" and rf_we = '1', "MemtoReg=0 selects ALU_Result");
        run_occupant(rec(x"0000AAAA", x"0000BBBB", 5, '1', '1', '0', '0', '0', '1'), 0);
        chk(wb_data = x"0000BBBB" and wb_rd = "101" and rf_we = '1', "MemtoReg=1 selects LD_Data");

        ----------------------------------------------------------------
        -- Held occupant: ONE RF event, payload retained for forwarding
        ----------------------------------------------------------------
        run_occupant(rec(x"12345678", x"00000000", 2, '1', '0', '0', '0', '0', '1'), 5);
        chk(n_rf = 1 and n_commit = 1, "held WB commits exactly once (RF writes=" & integer'image(n_rf) & ")");
        chk(fwd_valid = '1' and wb_data = x"12345678" and wb_rd = "010", "held WB payload still available to forwarding");
        chk(committed = '1', "committed bit set after commit");

        -- replacement resets the committed state
        run_occupant(rec(x"0000CAFE", x"00000000", 6, '1', '0', '0', '0', '0', '1'), 3);
        chk(n_rf = 1 and wb_data = x"0000CAFE", "replacement occupant commits once");

        -- back-to-back replacement on the very edge the old one commits
        n_rf := 0; n_commit := 0;
        wb_in <= rec(x"000000A1", Z32, 1, '1', '0', '0', '0', '0', '1'); load <= '1'; tick;
        count_events;                                   -- A visible, commit=1
        wb_in <= rec(x"000000B2", Z32, 2, '1', '0', '0', '0', '0', '1');
        tick; count_events;                             -- B visible, must commit
        load <= '0';
        chk(wb_data = x"000000B2" and rf_we = '1', "replacement preserves next instruction's commit");
        tick; count_events; tick; count_events;
        chk(n_rf = 2, "A and B each wrote once (n=" & integer'image(n_rf) & ")");

        -- NOP / CMP style occupant: valid but RegWrite=0 -> no RF write
        run_occupant(rec(x"DEAD0000", Z32, 4, '0', '0', '0', '0', '0', '1'), 2);
        chk(n_rf = 0 and n_commit = 1, "valid RegWrite=0 commits without RF write");
        -- invalid occupant: nothing
        run_occupant(rec(x"DEAD0000", Z32, 4, '1', '0', '1', '1', '1', '0'), 2);
        chk(n_rf = 0 and n_commit = 0 and n_ret = 0 and n_hlt = 0 and fwd_valid = '0', "Valid=0 produces no effects");
        -- kill_wb suppresses the commit
        kill_wb <= '1';
        run_occupant(rec(x"0000FFFF", Z32, 1, '1', '0', '0', '0', '0', '1'), 0);
        chk(n_rf = 0, "kill_wb suppresses commit");
        kill_wb <= '0';

        ----------------------------------------------------------------
        -- RET / RTI / HLT one-shot events (V37, V49 local part)
        ----------------------------------------------------------------
        run_occupant(rec(Z32, x"00000ABC", 0, '0', '0', '1', '0', '0', '1'), 4);
        chk(ret_pc = x"ABC", "RET uses stack word even when MemToReg is low");
        chk(n_ret = 1 and n_rti = 0, "RET fires once while held (n=" & integer'image(n_ret) & ")");
        run_occupant(rec(Z32, x"0000A123", 0, '0', '1', '1', '1', '0', '1'), 0);
        chk(ret_ev = '1' and rti_ev = '1' and ret_pc = x"123" and rti_flags = "1010",
            "RTI: PC load and flag restore in the SAME cycle, target=LD_Data[11:0]");
        tick; count_events; tick; count_events;
        chk(n_rti = 1 and n_ret = 1, "RTI fires once");
        run_occupant(rec(Z32, Z32, 0, '0', '0', '0', '0', '1', '1'), 5);
        chk(n_hlt = 1, "HLT reaches WB exactly once (n=" & integer'image(n_hlt) & ")");

        -- flush during hold: occupancy invalidated, no later effect
        run_occupant(rec(x"00001111", Z32, 7, '1', '0', '0', '0', '0', '1'), 1);
        flush <= '1'; tick; flush <= '0';
        chk(wb_q.valid = '0' and fwd_valid = '0' and wb_commit = '0', "flush clears occupancy even with Load=0");
        -- reset with a load in flight
        wb_in <= rec(ONE32, ONE32, 1, '1', '0', '0', '0', '0', '1'); load <= '1'; reset <= '1'; tick;
        reset <= '0'; load <= '0';
        chk(wb_q.valid = '0', "reset beats load");

        ----------------------------------------------------------------
        -- recovery_select (V38 + age ordering)
        ----------------------------------------------------------------
        wb_t <= x"111"; mem_t <= x"222"; ex2_t <= x"333";
        wb_v <= '0'; mem_v <= '0'; ex2_v <= '0'; wait for 1 ns;
        chk(rec_v = '0' and rec_s = REC_NONE, "no recovery");
        ex2_v <= '1'; wait for 1 ns;
        chk(rec_v = '1' and rec_t = x"333" and rec_s = REC_EX2 and ex2_sup = '0', "EX2 alone wins");
        mem_v <= '1'; wait for 1 ns;
        chk(rec_t = x"222" and rec_s = REC_MEM and ex2_sup = '1', "MEM controller older than EX2");
        wb_v <= '1'; wait for 1 ns;
        chk(rec_t = x"111" and rec_s = REC_WB and ex2_sup = '1' and mem_sup = '1', "V38 WB RET/RTI outranks everything younger");
        mem_v <= '0'; wait for 1 ns;
        chk(rec_s = REC_WB and ex2_sup = '1' and mem_sup = '0', "V38 older return suppresses younger EX2 branch");
        rs_reset <= '1'; wait for 1 ns;
        chk(rec_v = '0' and rec_s = REC_RESET, "reset overrides every recovery");
        rs_reset <= '0'; wb_v <= '0'; ex2_v <= '0'; wait for 1 ns;

        ----------------------------------------------------------------
        -- halt_control
        ----------------------------------------------------------------
        -- V39: HLT detected in ID: refill blocked in the SAME cycle, early latch next
        h_valid <= '1'; h_hlt <= '1'; wait for 1 ns;
        chk(stop_if = '1' and early = '0' and final = '0', "V39 Stop_IF combinational on detection cycle");
        tick;
        chk(early = '1' and final = '0', "V39 early halt latched");
        h_valid <= '0'; h_hlt <= '0'; wait for 1 ns;            -- HLT consumed by ID
        chk(stop_if = '1', "V39 no refill after HLT leaves ID");
        tick; tick;
        chk(final = '0' and stop_if = '1', "V39 final halt waits for WB commit");
        h_wbhlt <= '1'; tick; h_wbhlt <= '0';
        chk(final = '1' and stop_if = '1', "V39 final halt set by one-shot WB HLT");
        -- V49: final stop persists through other activity until reset
        h_valid <= '1'; h_hlt <= '0'; h_kill <= '1'; tick; h_kill <= '0'; h_valid <= '0'; tick; tick;
        chk(final = '1' and stop_if = '1', "V49 final halt persists (even through older recovery)");
        h_reset <= '1'; tick; h_reset <= '0'; wait for 1 ns;
        chk(final = '0' and early = '0' and stop_if = '0', "reset clears early and final halt");

        -- V40: wrong-path HLT in ID on the same cycle an older branch wins
        h_valid <= '1'; h_hlt <= '1'; h_kill <= '1'; wait for 1 ns;
        chk(stop_if = '0', "V40 squashed HLT does not stop Fetch");
        tick;
        chk(early = '0', "V40 early halt not set by squashed HLT");
        h_valid <= '0'; h_hlt <= '0'; h_kill <= '0'; wait for 1 ns;
        chk(stop_if = '0', "V40 correct-target fetch resumes");
        -- early halt already latched, then an older recovery arrives
        h_valid <= '1'; h_hlt <= '1'; tick; h_valid <= '0'; h_hlt <= '0';
        chk(early = '1' and stop_if = '1', "early halt set for the recovery test");
        h_kill <= '1'; wait for 1 ns;
        chk(stop_if = '0', "V40 older recovery lifts Stop_IF in the same cycle");
        tick; h_kill <= '0'; wait for 1 ns;
        chk(early = '0' and stop_if = '0', "V40 early halt cleared by older recovery");
        -- early halt never sets final
        chk(final = '0', "early halt is not final");

        if errs = 0 then
            report "TB_WRITEBACK_HALT: ALL CHECKS PASSED" severity note;
        else
            report "TB_WRITEBACK_HALT: " & integer'image(errs) & " FAILURES" severity failure;
        end if;
        done <= true;
        wait;
    end process;
end architecture sim;