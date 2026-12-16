library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Cross-member Option B IN path smoke test:
-- IN_PORT -> EX1 sampler -> EX1/EX2 record -> EX2/MEM record -> MEM ld_data.
-- A simultaneous, deliberately distinct RAM response checks that IO_Read
-- selects the EX1-captured payload at the real Member 4 MEM wrapper.
entity tb_in_ex1_to_mem is
end entity tb_in_ex1_to_mem;

architecture test of tb_in_ex1_to_mem is
  constant C_IN_SAMPLE : std_logic_vector(31 downto 0) := x"12345678";
  constant C_RAM_DATA  : std_logic_vector(31 downto 0) := x"DEADBEEF";

  signal clk, reset : std_logic := '0';
  signal ex1_valid, ex1_io_read, ex1_older_kill, ex1_advance : std_logic := '0';
  signal in_port, input_data : std_logic_vector(31 downto 0) := (others => '0');
  signal ex1_d, ex1_q : ex1_ex2_t := EX1_EX2_BUBBLE;
  signal ex2_d, ex2_q : ex2_mem_t := EX2_MEM_BUBBLE;
  signal ex1_load, ex2_load : std_logic := '0';

  signal data_read_accepted, resp_valid : std_logic := '0';
  signal resp_owner : std_logic_vector(1 downto 0) := "00";
  signal resp_addr, data_addr : std_logic_vector(11 downto 0) := (others => '0');
  signal resp_data, mem_load_data, ld_data : std_logic_vector(31 downto 0) := (others => '0');
  signal data_read_req, mem_data_stall, mem_done : std_logic;
begin
  clk <= not clk after 5 ns;

  u_input : entity work.input_interface(rtl)
    port map (
      clk => clk, reset => reset, ex1_valid => ex1_valid,
      io_read => ex1_io_read, ex1_older_kill => ex1_older_kill,
      ex1_advance => ex1_advance, in_port => in_port,
      input_data => input_data
    );

  -- Model EX1's record construction at its boundary. The sampled value and
  -- IN control are captured together, with the instruction's valid bit.
  process (input_data, ex1_io_read, ex1_valid)
    variable v : ex1_ex2_t;
  begin
    v := EX1_EX2_BUBBLE;
    v.payload := input_data;
    v.ctrl.io_read := ex1_io_read;
    v.valid := ex1_valid;
    ex1_d <= v;
  end process;

  u_ex1_ex2 : entity work.ex1_ex2_register(rtl)
    port map (
      clk => clk, rst => reset, flush => '0', load => ex1_load,
      consume => '0', valid_in => ex1_valid,
      data_in => ex1_d, data_out => ex1_q
    );

  -- Model EX2's record transform: carry the IN payload and its controls.
  process (ex1_q)
    variable v : ex2_mem_t;
  begin
    v := EX2_MEM_BUBBLE;
    v.payload := ex1_q.payload;
    v.ctrl.io_read := ex1_q.ctrl.io_read;
    v.valid := ex1_q.valid;
    ex2_d <= v;
  end process;

  u_ex2_mem : entity work.ex2_mem_register(rtl)
    port map (
      clk => clk, rst => reset, flush => '0', load => ex2_load,
      consume => '0', valid_in => ex1_q.valid,
      data_in => ex2_d, data_out => ex2_q
    );

  u_mem : entity work.mem_stage(structural)
    port map (
      clk => clk, reset => reset,
      mem_valid => ex2_q.valid, mem_advance => '0', older_kill => '0',
      l_s_addr => x"123", alu_result => (others => '0'),
      st_data => (others => '0'), seq_pc => x"456", int_idx => '0', rd => "001",
      is_mem_read => '1', is_mem_write => '0', io_read => ex2_q.ctrl.io_read,
      io_write => '0', mem_addr_sel => '0', mem_wdata_sel => '0',
      sp_we => '0', sp_addr_sel => '0', sp_update_sel => "00",
      is_int => '0', is_ret_rti => '0', is_rti => '0', is_hlt => '0',
      regwrite => '1', memtoreg => '1', ex2_mem_input_data => ex2_q.payload,
      current_ccr => "0000", intr => '0', final_halted => '1',
      data_read_accepted => data_read_accepted, write_accepted => '0',
      resp_valid => resp_valid, resp_owner => resp_owner,
      resp_addr => resp_addr, resp_data => resp_data,
      int_write_accepted => '0', int_read_accepted => '0',
      stages_empty => '0', fetch_idle => '1', partial_header => '0',
      w1_outstanding => '0', boot_pc_load => '0', boot_pc => (others => '0'),
      packet_fire => '0', candidate_seq_pc => (others => '0'),
      pred_taken => '0', pred_pc => (others => '0'),
      recovery_valid => '0', recovery_pc => (others => '0'),
      data_read_req => data_read_req, data_write_req => open,
      data_addr => data_addr, data_wdata => open,
      int_read_req => open, int_write_req => open, int_addr => open,
      int_wdata => open, int_busy => open, int_active => open,
      irq_drain => open, irq_allow_w2 => open, irq_pending => open,
      irq_resume_pc => open, int_recovery_valid => open,
      int_recovery_pc => open, sw_int_consume => open, sp_value => open,
      out_port => open, mem_data_stall => mem_data_stall, mem_stall => open,
      mem_done => mem_done, mem_load_data => mem_load_data, ld_data => ld_data,
      rti_pc => open, rti_ccr => open, wb_alu_result => open, wb_rd => open,
      wb_regwrite => open, wb_memtoreg => open, wb_is_ret_rti => open,
      wb_is_rti => open, wb_is_hlt => open, wb_valid => open
    );

  process
  begin
    reset <= '1';
    wait until clk = '1'; wait for 1 ns;
    wait until clk = '1'; wait for 1 ns;
    reset <= '0';

    -- Begin a held IN. The live value is captured at the first held edge.
    ex1_valid <= '1'; ex1_io_read <= '1'; ex1_advance <= '0';
    in_port <= C_IN_SAMPLE;
    wait for 1 ns;
    assert input_data = C_IN_SAMPLE
      report "IN sample was not visible from the EX1 input port" severity failure;
    wait until clk = '1'; wait for 1 ns;
    in_port <= x"AAAAAAAA";
    wait for 1 ns;
    assert input_data = C_IN_SAMPLE
      report "IN sample changed while EX1 was held" severity failure;
    wait until clk = '1'; wait for 1 ns;
    assert input_data = C_IN_SAMPLE
      report "EX1 sampler resampled IN_PORT during the hold" severity failure;

    -- Advance EX1 and capture its sampled payload in the first typed record.
    ex1_advance <= '1'; ex1_load <= '1';
    wait until clk = '1'; wait for 1 ns;
    ex1_load <= '0'; ex1_valid <= '0'; ex1_io_read <= '0'; ex1_advance <= '0';
    assert ex1_q.valid = '1' and ex1_q.ctrl.io_read = '1' and
           ex1_q.payload = C_IN_SAMPLE
      report "EX1/EX2 record did not carry the captured IN value and control" severity failure;

    -- Transfer the same instruction payload through the EX2/MEM register.
    ex2_load <= '1';
    wait until clk = '1'; wait for 1 ns;
    ex2_load <= '0';
    assert ex2_q.valid = '1' and ex2_q.ctrl.io_read = '1' and
           ex2_q.payload = C_IN_SAMPLE
      report "EX2/MEM record did not preserve the EX1 IN sample" severity failure;

    -- Ask the real MEM wrapper to accept a different RAM value for this
    -- synthetic mux-priority probe. For an IN, ld_data must still be EX1 data.
    wait for 1 ns;
    assert data_read_req = '1'
      report "MEM wrapper did not issue the probe RAM read" severity failure;
    data_read_accepted <= '1';
    wait until clk = '1'; wait for 1 ns;
    data_read_accepted <= '0';
    resp_owner <= "10"; resp_addr <= data_addr; resp_data <= C_RAM_DATA;
    resp_valid <= '1';
    wait for 1 ns;
    assert mem_load_data = C_RAM_DATA
      report "Test setup failed to produce the distinct RAM response" severity failure;
    assert ld_data = C_IN_SAMPLE
      report "IN MEM/WB data came from RAM instead of the EX1 sample" severity failure;
    wait until clk = '1'; wait for 1 ns;
    assert mem_load_data = C_RAM_DATA and ld_data = C_IN_SAMPLE
      report "MEM did not preserve the IN-versus-RAM source distinction" severity failure;

    report "PASS: EX1 IN sample carried through both records and selected by MEM" severity note;
    wait;
  end process;
end architecture test;
