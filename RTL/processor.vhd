library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Keep observation ports on the core so the FPGA wrapper only exposes ISA I/O.
entity processor_core is
  generic (SIM_HEX : string := ""; INIT_MIF : string := "../programs/integration.mif");
  port (
    clk, reset, intr : in std_logic;
    in_port : in word_t;
    out_port : out word_t;
    regs : out reg_array_t;
    pc, sp : out word_t;
    flags : out ccr_t;
    halted, store_commit, out_commit : out std_logic
  );
end entity;

architecture structural of processor_core is
  signal hazard_stall : std_logic;
  signal candidate, fd : if_id_t;
  signal dx_next, dx : id_ex1_t;
  signal xx_next, xx : ex1_ex2_t;
  signal xm_next, xm : ex2_mem_t;
  signal mw_next, mw : mem_wb_t;

  signal boot_req, boot_ok, boot_response, running, fetch_req, fetch_ok, fetch_response : std_logic;
  signal fetch_addr, response_addr, ram_addr, bus_addr, data_addr, int_addr : addr_t;
  signal response, ram_q, ram_d, bus_data, data_wdata, int_wdata : word_t;
  signal ram_en, ram_we, bus_read, bus_write, data_read, data_write, int_read, int_write : std_logic;
  signal data_rd_ok, data_wr_ok, int_rd_ok, int_wr_ok, data_response, int_response, mem_response : std_logic;
  signal owner_code : std_logic_vector(1 downto 0);
  signal packet_fire, redirect, fetch_idle, partial, drain, stop_if, final_halt : std_logic;
  signal mem_hold, int_active, int_busy, int_consume, empty, mem_done : std_logic;
  signal mem_redirect, branch_redirect, returning, recovery, rti, halt_event : std_logic;
  signal fetch_prediction, ex2_prediction, resolved_pc : addr_t;
  signal resolved_redirect : std_logic;
  signal mem_pc, branch_pc, ret_pc, recovery_pc, xm_ea_addr : addr_t;
  signal load_fd, load_dx, load_xx, load_xm, load_mw : std_logic;
  signal flush_fd, flush_dx, flush_xx, flush_xm, flush_mw : std_logic;
  signal id_serial, dx_serial, xx_serial, xm_serial, issue, consume, id_hlt, phase : std_logic;
  signal use_a, use_b, rf_we, wb_forward, operands_ready, ex1_fire, ex2_fire, taken : std_logic;
  signal src_a, src_b, wb_rd : reg_id_t;
  signal wb_data, mem_data : word_t;
  signal ccr_value, restored : ccr_t;
  signal alu_result, input_sample, store_value : word_t;
  signal ex1_forwarded_a : word_t;
  signal ex_rf_a, ex_rf_b : word_t;
  signal xx_ready, fd_busy, irq_fence : std_logic;
  signal alu_flags_i : std_logic_vector(2 downto 0);
  signal shift_active, shift_is_shl, shift_busy, shift_hold : std_logic;
  signal shift_running, eff_flag_c : std_logic;
  signal ex1_alu_op : std_logic_vector(3 downto 0);
  signal shift_result : word_t;
  signal shift_c : std_logic;
  signal load_fd_eff, load_dx_eff, issue_eff : std_logic;
begin
  flags <= ccr_value;
  halted <= final_halt;
  store_commit <= data_wr_ok or int_wr_ok;
  out_commit <= mem_done and xm.ctrl.io_write;

  -- Only an accepted read owns the next cycle's reply.
  bus_read <= int_read when int_active = '1' else data_read;
  bus_write <= int_write when int_active = '1' else data_write;
  bus_addr <= int_addr when int_active = '1' else data_addr;
  bus_data <= int_wdata when int_active = '1' else data_wdata;
  mem_response <= data_response or int_response;
  owner_code <= "11" when int_response = '1' else "10";

  ram : entity work.unified_ram generic map (SIM_HEX, INIT_MIF)
    port map (clk, ram_en, ram_we, ram_addr, ram_d, ram_q);

  -- Fetch discards stale replies locally on recovery. Keeping the raw reply
  -- visible to IRQ drain avoids a path from EX2 recovery back to EX2 advance.
  arbiter : entity work.memory_controller generic map (g_check_conflict => false) port map (
    clk, reset, running, boot_req, boot_ok, boot_response, fetch_req, '0',
    fetch_addr, fetch_ok, fetch_response, int_active, bus_read, bus_write,
    bus_addr, bus_data, data_rd_ok, data_wr_ok, int_rd_ok, int_wr_ok,
    data_response, int_response, ram_en, ram_we, ram_addr, ram_d, ram_q,
    response_addr, response);

  counter : entity work.pc_controller port map (
    clk, reset, boot_ok, boot_response, response, fetch_ok, recovery, recovery_pc,
    redirect, fetch_prediction, pc, fetch_addr, boot_req, running);

  -- An IF prediction discards younger buffered words inside fetch_unit only.
  load_fd_eff <= load_fd and not shift_busy;
  load_dx_eff <= load_dx and not shift_busy;
  issue_eff   <= issue and not shift_busy;
  fd_busy <= not load_fd_eff;
  irq_fence <= drain or int_busy;
  fetch : entity work.fetch_unit port map (
    clk, reset, running, fetch_response, response, response_addr, fd_busy,
    consume, stop_if, recovery, flush_fd, irq_fence, fetch_prediction,
    candidate.pred_taken, candidate.pred_valid, fetch_req, candidate.valid,
    packet_fire, redirect, fetch_idle, partial, candidate.w1, candidate.w2,
    candidate.pc, candidate.seq_pc, open);
  predictor : entity work.static_predictor port map (
    candidate.valid, candidate.w1(31 downto 27), candidate.seq_pc,
    candidate.w2(11 downto 0), candidate.pred_valid, candidate.pred_taken, fetch_prediction);
  if_id : entity work.if_id_register port map (
    clk, reset, flush_fd, packet_fire, consume, candidate, fd);

  decode_stage : entity work.id_stage generic map (g_late_rf_read => true) port map (
    clk, reset, fd, flush_fd, issue_eff, rf_we, wb_rd, wb_data, dx_next,
    consume, open, phase, open, open, id_hlt, use_a, use_b, src_a, src_b, regs,
    dx.rsrc1, dx.rsrc2, ex_rf_a, ex_rf_b);
  id_ex1 : entity work.id_ex1_register port map (clk, reset, flush_dx, load_dx_eff, dx_next, dx);
  halt : entity work.halt_control port map (
    clk, reset, fd.valid, id_hlt, recovery, halt_event, stop_if, open, final_halt);
  recover : entity work.recovery_select port map (
    reset, returning, ret_pc, mem_redirect, mem_pc, branch_redirect, branch_pc,
    recovery, recovery_pc, open, open, open);

  id_serial <= dx_next.ctrl.is_int or dx_next.ctrl.is_ret_rti or dx_next.ctrl.is_hlt;
  dx_serial <= dx.ctrl.is_int or dx.ctrl.is_ret_rti or dx.ctrl.is_hlt;
  xx_serial <= xx.ctrl.is_int or xx.ctrl.is_ret_rti or xx.ctrl.is_hlt;
  xm_serial <= xm.ctrl.is_int or xm.ctrl.is_ret_rti or xm.ctrl.is_hlt;
  hazards : entity work.hazard_control port map (
    if_id_valid => fd.valid, if_id_rsrc1 => src_a, if_id_rsrc2 => src_b,
    if_id_use_a => use_a, if_id_use_b => use_b, id_is_serializing => id_serial,
    id_is_swap => dx_next.is_swap, swap_phase => phase, id_micro_ready => '1',
    id_ex1_valid => dx.valid, id_ex1_rd => dx.rdst, id_ex1_regwrite => dx.ctrl.reg_write,
    id_ex1_is_mem_read => dx.ctrl.is_mem_read, id_ex1_io_read => dx.ctrl.io_read,
    id_ex1_is_serializing => dx_serial,
    ex1_ex2_valid => xx.valid, ex1_ex2_rd => xx.rd, ex1_ex2_regwrite => xx.ctrl.reg_write,
    ex1_ex2_is_mem_read => xx.ctrl.is_mem_read, ex1_ex2_io_read => xx.ctrl.io_read,
    ex1_ex2_is_serializing => xx_serial,
    ex2_mem_valid => xm.valid, ex2_mem_rd => xm.rd, ex2_mem_regwrite => xm.ctrl.reg_write,
    ex2_mem_is_mem_read => xm.ctrl.is_mem_read, ex2_mem_io_read => xm.ctrl.io_read,
    ex2_mem_result_ready => mem_done, ex2_mem_is_serializing => xm_serial,
    mem_data_stall => mem_hold, int_busy => int_busy, stop_if => stop_if,
    wb_return_commit => returning, mem_int_recovery => mem_redirect,
    ex2_branch_recovery => branch_redirect, if_predicted_redirect => redirect,
    if_id_advance => load_fd, id_ex1_advance => load_dx, ex1_ex2_advance => load_xx,
    ex2_mem_advance => load_xm, mem_wb_advance => load_mw, if_id_flush => flush_fd,
    id_ex1_flush => flush_dx, ex1_ex2_flush => flush_xx, ex2_mem_flush => flush_xm,
    mem_wb_flush => flush_mw, fetch_flush => open, id_micro_fire => issue,
    id_consumes => open, id_insert_bubble => open, hazard_stall => hazard_stall);

  ex1_fire <= dx.valid and load_xx and not flush_dx and not reset and not shift_busy;
  xx_ready <= not (xx.ctrl.is_mem_read or xx.ctrl.io_read);
  mw_next.data <= select_wb_data(xm.payload, mem_data, xm.ctrl.mem_to_reg, xm.ctrl.is_ret_rti);
  sample_input : entity work.input_interface port map (
    clk, reset, dx.valid, dx.ctrl.io_read, flush_dx, load_xx, in_port, input_sample);
  ex1_alu_op <= ALU_PASS_A when (dx.is_shift = '1' and (shift_running = '1' or dx.w2 = x"00000000")) else
                ALU_NOP when dx.is_shift = '1' else
                dx.alu_op;
  execute1 : entity work.ex1_stage generic map (g_has_shifter => false) port map (
    is_swap => dx.is_swap, swap_phase => dx.swap_phase,
    src_a_id => dx.rsrc1, src_b_id => dx.rsrc2, use_a => dx.use_a, use_b => dx.use_b,
    rf_a => ex_rf_a, rf_b => ex_rf_b,
    ex1_valid => xx.valid, ex1_regwrite => xx.ctrl.reg_write, ex1_rd => xx.rd,
    ex1_ready => xx_ready, ex1_data => xx.payload,
    ex2_valid => xm.valid, ex2_regwrite => xm.ctrl.reg_write, ex2_rd => xm.rd,
    -- Load dependencies stall in decode through EX2. The first
    -- consumer can see a load only in WB. IN already uses xm.payload.
    ex2_ready => mem_done, ex2_data => xm.payload,
    wb_valid => wb_forward, wb_regwrite => mw.reg_write, wb_rd => wb_rd,
    wb_ready => '1', wb_data => wb_data, alu_op => ex1_alu_op, alu_src2_imm => dx.alu_src2,
    en_c => dx.en_c, is_shift => dx.is_shift, w2 => dx.w2,
    ext_a_sel => shift_running, ext_a_data => shift_result,
    fwd_a => ex1_forwarded_a, fwd_b => open,
    base => xx_next.base, store_data => store_value, alu_result => alu_result,
    alu_flags => alu_flags_i, en_c_eff => xx_next.en_c_eff, operands_ready => operands_ready);
  shift_active <= dx.valid and dx.is_shift;
  shift_is_shl <= '1' when dx.alu_op = ALU_SHL else '0';
  shift_hold   <= not load_xx;
  shifter : entity work.iter_shifter port map (
    clk => clk, reset => reset, flush => flush_dx, downstream_hold => shift_hold,
    active => shift_active, is_shl => shift_is_shl,
    operand_a => ex1_forwarded_a, shift_amount => dx.w2,
    busy => shift_busy, running_out => shift_running,
    result => shift_result, flag_c => shift_c);

  -- synthesis translate_off
  check_issue : process(clk)
    variable swap_pending : boolean := false;
    variable swap_original : word_t := (others => '0');
  begin
    if rising_edge(clk) then
      assert ex1_fire /= '1' or operands_ready = '1'
        report "EX1 advanced with an unavailable operand" severity failure;
      if ex1_fire = '1' and xm.valid = '1' and xm.ctrl.is_mem_read = '1' and xm.ctrl.reg_write = '1' then
        assert not (((dx.use_a = '1' or (dx.is_swap = '1' and dx.swap_phase = '1')) and dx.rsrc1 = xm.rd)
                    or (dx.use_b = '1' and dx.rsrc2 = xm.rd))
          report "Load consumer reached EX1 before WB" severity failure;
      end if;
      if ex2_fire = '1' then
        assert (xx.branch_type = BR_NONE and xx.pred_valid = xx.pred_taken) or
               (xx.branch_type /= BR_NONE and xx.pred_taken = '0' and xx.pred_valid = '1')
          report "Static prediction contract changed" severity failure;
        assert resolved_redirect = branch_redirect and
               (branch_redirect = '0' or resolved_pc = branch_pc)
          report "Static recovery mismatch" severity failure;
        assert not ((xx.ctrl.mem_addr_sel = MEM_ADDR_LS and (xx.ctrl.is_mem_read = '1' or xx.ctrl.is_mem_write = '1'))
                    and (xx.ctrl.mem_wdata_sel = MEM_WDATA_SEQ_PC or xx.ctrl.is_int = '1'))
          report "EX2/MEM ls_addr and seq_pc lifetimes overlapped" severity failure;
      end if;
      if packet_fire = '1' then
        if candidate.pred_taken = '1' then
          assert fetch_prediction = candidate.w2(11 downto 0)
            report "fetch_prediction mismatch on taken prediction" severity failure;
        else
          assert fetch_prediction = candidate.seq_pc
            report "fetch_prediction mismatch on fall-through" severity failure;
        end if;
      end if;
      if reset = '1' or flush_dx = '1' then
        swap_pending := false;
      elsif ex1_fire = '1' and dx.is_swap = '1' then
        if dx.swap_phase = '0' then
          swap_original := ex1_forwarded_a;
          swap_pending := true;
        else
          assert swap_pending and xx.valid = '1' and xx.ctrl.reg_write = '1' and xx.rd = dx.rsrc1
            report "SWAP phase 1 lost its phase 0 producer" severity failure;
          assert ex1_forwarded_a = swap_original
            report "SWAP phase 1 did not recover forwarded F1" severity failure;
          swap_pending := false;
        end if;
      end if;
    end if;
  end process;
  -- synthesis translate_on
  -- synthesis translate_off
  -- Count each stalled edge once, even if multiple causes overlap.
  performance : process(clk)
    variable cycles, stalls, hazards_seen, holds, flushes : natural := 0;
  begin
    if rising_edge(clk) then
      if reset = '1' then
        cycles := 0; stalls := 0; hazards_seen := 0; holds := 0; flushes := 0;
      elsif final_halt = '0' then
        cycles := cycles + 1;
        if hazard_stall = '1' then hazards_seen := hazards_seen + 1; end if;
        if load_dx_eff = '0' then holds := holds + 1; end if;
        if hazard_stall = '1' or load_dx_eff = '0' then stalls := stalls + 1; end if;
        if flush_fd = '1' then flushes := flushes + 1; end if;
        if halt_event = '1' then
          report "PERF " & SIM_HEX & " cycles=" & integer'image(cycles) &
            " stalls=" & integer'image(stalls) & " hazards=" & integer'image(hazards_seen) &
            " holds=" & integer'image(holds) & " flushes=" & integer'image(flushes);
        end if;
      end if;
    end if;
  end process;
  -- synthesis translate_on
  -- CALL uses seq_pc separately. No writing instruction needs both
  -- the ALU result and the forwarded store or output word.
  xx_next.payload <= input_sample when dx.ctrl.io_read = '1' else
                     store_value when dx.ctrl.io_write = '1' or dx.ctrl.is_mem_write = '1' else
                     alu_result;
  eff_flag_c <= shift_c when dx.is_shift = '1' else alu_flags_i(2);
  xx_next.alu_flags <= eff_flag_c & alu_flags_i(1 downto 0);
  xx_next.valid <= ex1_fire;
  xx_next.rd <= dx.rdst;
  xx_next.w2 <= dx.w2(11 downto 0);
  xx_next.pc <= dx.pc;
  xx_next.pred_taken <= dx.pred_taken;
  xx_next.pred_valid <= dx.pred_valid;
  xx_next.en_z <= dx.en_z;
  xx_next.en_n <= dx.en_n;
  xx_next.branch_type <= dx.branch_type;
  xx_next.int_idx <= dx.int_idx;
  xx_next.ctrl <= dx.ctrl;
  xx_next.seq_pc <= dx.seq_pc;
  ex1_ex2 : entity work.ex1_ex2_register port map (
    clk, reset, flush_xx, load_xx, '0', ex1_fire, xx_next, xx);

  ex2_fire <= xx.valid and load_xm and not flush_xx and not reset;
  -- Static prediction takes JMP/CALL to the exact target. Conditional
  -- branches fall through, so only a taken conditional can redirect.
  -- A target equal to fall-through must not generate a flush.
  ex2_prediction <= xx.w2 when xx.pred_taken = '1' else xx.seq_pc;
  branch_pc <= xx.w2;
  branch_redirect <= ex2_fire and taken when xx.branch_type /= BR_NONE
                     and xx.w2 /= xx.seq_pc else '0';
  execute2 : entity work.ex2_stage port map (
    xx.base, xx.w2, xx.branch_type, xx.w2, xx.seq_pc, ex2_prediction, xx.pred_valid,
    ccr_value, ex2_fire, flush_xx, xm_ea_addr, taken, open, open, resolved_redirect, resolved_pc);
  status : entity work.ccr port map (
    clk, reset, ex2_fire, flush_xx, xx.alu_flags, xx.en_z, xx.en_n, xx.en_c_eff,
    xx.branch_type, taken, rti, restored, ccr_value);
  -- LDD/STD consume ls_addr; CALL/SW INT consume seq_pc. Lifetimes are disjoint.
  xm_next.ls_addr <= xm_ea_addr when xx.ctrl.mem_addr_sel = MEM_ADDR_LS and
                     (xx.ctrl.is_mem_read = '1' or xx.ctrl.is_mem_write = '1')
                     else xx.seq_pc;
  xm_next.valid <= ex2_fire;
  xm_next.payload <= xx.payload;
  xm_next.rd <= xx.rd;
  xm_next.int_idx <= xx.int_idx;
  xm_next.ctrl <= xx.ctrl;
  xm_next.seq_pc <= (others => '0');
  -- INT completes while the pipeline is held. Consume its slot exactly once.
  ex2_mem : entity work.ex2_mem_register port map (
    clk, reset, flush_xm, load_xm, int_consume, ex2_fire, xm_next, xm);

  empty <= running and not (fd.valid or dx.valid or xx.valid or xm.valid or mw.valid);
  memory_stage : entity work.mem_stage generic map (g_lockstep_ram => true) port map (
    clk => clk, reset => reset, mem_valid => xm.valid, mem_advance => load_xm,
    older_kill => returning, l_s_addr => xm.ls_addr, alu_result => xm.payload,
    st_data => xm.payload, seq_pc => xm.ls_addr, int_idx => xm.int_idx, rd => xm.rd,
    is_mem_read => xm.ctrl.is_mem_read, is_mem_write => xm.ctrl.is_mem_write,
    io_read => xm.ctrl.io_read, io_write => xm.ctrl.io_write, mem_addr_sel => xm.ctrl.mem_addr_sel,
    mem_wdata_sel => xm.ctrl.mem_wdata_sel, sp_we => xm.ctrl.sp_we, sp_addr_sel => xm.ctrl.sp_addr_sel,
    sp_update_sel => xm.ctrl.sp_update_sel, is_int => xm.ctrl.is_int, is_ret_rti => xm.ctrl.is_ret_rti,
    is_rti => xm.ctrl.is_rti, is_hlt => xm.ctrl.is_hlt, regwrite => xm.ctrl.reg_write,
    memtoreg => xm.ctrl.mem_to_reg, ex2_mem_input_data => xm.payload,
    current_ccr => ccr_value, intr => intr, final_halted => final_halt,
    data_read_accepted => data_rd_ok, write_accepted => data_wr_ok,
    resp_valid => mem_response, resp_owner => owner_code,
    resp_addr => response_addr, resp_data => response,
    int_write_accepted => int_wr_ok, int_read_accepted => int_rd_ok,
    stages_empty => empty, fetch_idle => fetch_idle, partial_header => partial,
    w1_outstanding => fetch_response, boot_pc_load => boot_response,
    boot_pc => response(11 downto 0), packet_fire => packet_fire,
    candidate_seq_pc => fetch_prediction, pred_taken => '0',
    pred_pc => fetch_prediction, recovery_valid => recovery, recovery_pc => recovery_pc,
    data_read_req => data_read, data_write_req => data_write, data_addr => data_addr,
    data_wdata => data_wdata, int_read_req => int_read, int_write_req => int_write,
    int_addr => int_addr, int_wdata => int_wdata, int_busy => int_busy, int_active => int_active,
    irq_drain => drain, irq_allow_w2 => open, irq_pending => open, irq_resume_pc => open,
    int_recovery_valid => mem_redirect, int_recovery_pc => mem_pc,
    sw_int_consume => int_consume, sp_value => sp, out_port => out_port,
    mem_data_stall => mem_hold, mem_stall => open, mem_done => mem_done, mem_load_data => open,
    ld_data => mem_data, rti_pc => open, rti_ccr => open,
    wb_alu_result => open, wb_rd => mw_next.rd, wb_regwrite => mw_next.reg_write,
    wb_memtoreg => open, wb_is_ret_rti => mw_next.is_ret_rti,
    wb_is_rti => mw_next.is_rti, wb_is_hlt => mw_next.is_hlt, wb_valid => mw_next.valid);

  write_back : entity work.wb_stage port map (
    clk, reset, flush_mw, load_mw, '0', mw_next, mw, open, wb_data, wb_rd,
    open, rf_we, wb_forward, returning, ret_pc, rti, restored, halt_event);
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity processor is
  generic (SIM_HEX : string := ""; INIT_MIF : string := "../programs/integration.mif");
  port (clk, reset, intr : in std_logic; in_port : in word_t; out_port : out word_t);
end entity;

architecture rtl of processor is
begin
  core : entity work.processor_core generic map (SIM_HEX, INIT_MIF)
    port map (clk, reset, intr, in_port, out_port, open, open, open, open, open, open, open);
end architecture;
