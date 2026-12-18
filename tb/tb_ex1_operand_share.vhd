library ieee;
use ieee.std_logic_1164.all;

entity tb_ex1_operand_share is end entity;

architecture test of tb_ex1_operand_share is
  signal clk, rst : std_logic := '0';
  signal is_swap, swap_phase, temp_capture, temp_phase1_fire, older_kill : std_logic := '0';
  signal src_a_id, src_b_id : std_logic_vector(2 downto 0) := "001";
  signal use_a, use_b : std_logic := '1';
  signal rf_a, rf_b : std_logic_vector(31 downto 0) := (others => '0');
  signal ex1_valid, ex1_regwrite, ex1_ready : std_logic := '0';
  signal ex1_rd : std_logic_vector(2 downto 0) := "000";
  signal ex1_data : std_logic_vector(31 downto 0) := (others => '0');
  signal ex2_valid, ex2_regwrite, ex2_ready : std_logic := '0';
  signal ex2_rd : std_logic_vector(2 downto 0) := "000";
  signal ex2_data : std_logic_vector(31 downto 0) := (others => '0');
  signal wb_valid, wb_regwrite, wb_ready : std_logic := '0';
  signal wb_rd : std_logic_vector(2 downto 0) := "000";
  signal wb_data : std_logic_vector(31 downto 0) := (others => '0');
  signal alu_op : std_logic_vector(3 downto 0) := "0101";
  signal alu_src2_imm, en_c, is_shift : std_logic := '0';
  signal w2 : std_logic_vector(31 downto 0) := (others => '0');
  signal fwd_a, fwd_b, store_data, alu_result : std_logic_vector(31 downto 0);
  signal base : std_logic_vector(11 downto 0);
  signal alu_flags : std_logic_vector(2 downto 0);
  signal en_c_eff, operands_ready : std_logic;
begin
  dut : entity work.ex1_stage
    port map (
      is_swap => is_swap, swap_phase => swap_phase,
      src_a_id => src_a_id, src_b_id => src_b_id,
      use_a => use_a, use_b => use_b, rf_a => rf_a, rf_b => rf_b,
      ex1_valid => ex1_valid, ex1_regwrite => ex1_regwrite, ex1_rd => ex1_rd,
      ex1_ready => ex1_ready, ex1_data => ex1_data,
      ex2_valid => ex2_valid, ex2_regwrite => ex2_regwrite, ex2_rd => ex2_rd,
      ex2_ready => ex2_ready, ex2_data => ex2_data,
      wb_valid => wb_valid, wb_regwrite => wb_regwrite, wb_rd => wb_rd,
      wb_ready => wb_ready, wb_data => wb_data,
      alu_op => alu_op, alu_src2_imm => alu_src2_imm, en_c => en_c,
      is_shift => is_shift, w2 => w2, fwd_a => fwd_a, fwd_b => fwd_b,
      base => base, store_data => store_data, alu_result => alu_result,
      alu_flags => alu_flags, en_c_eff => en_c_eff, operands_ready => operands_ready);

  process
    procedure tick is
    begin
      wait for 5 ns;
      clk <= '1';
      wait for 5 ns;
      clk <= '0';
      wait for 1 ns;
    end procedure;
  begin
    rst <= '1';
    tick;
    rst <= '0';
    rf_a <= x"00000010"; rf_b <= x"00000020";
    wait for 1 ns;
    assert fwd_a = x"00000010" and fwd_b = x"00000020" and
           store_data = x"00000020" and alu_result = x"00000030" and operands_ready = '1'
      report "RF operand/store path mismatch" severity failure;

    src_a_id <= "010"; src_b_id <= "010";
    rf_a <= x"00000008"; rf_b <= x"00000004";
    ex1_valid <= '1'; ex1_regwrite <= '1'; ex1_rd <= "010";
    ex1_ready <= '1'; ex1_data <= x"00000040";
    ex2_valid <= '1'; ex2_regwrite <= '1'; ex2_rd <= "010";
    ex2_ready <= '1'; ex2_data <= x"00000020";
    wb_valid <= '1'; wb_regwrite <= '1'; wb_rd <= "010";
    wb_ready <= '1'; wb_data <= x"00000010";
    wait for 1 ns;
    assert fwd_a = x"00000040" and fwd_b = x"00000040" and
           store_data = x"00000040" and alu_result = x"00000080" and operands_ready = '1'
      report "EX1 producer was not shared by A, B and store" severity failure;

    ex1_ready <= '0';
    wait for 1 ns;
    assert fwd_b = x"00000040" and store_data = x"00000040" and
           alu_result = x"00000080" and operands_ready = '0'
      report "Unready youngest producer fell through or lost its stall" severity failure;

    ex1_valid <= '0'; src_a_id <= "001"; src_b_id <= "010";
    rf_a <= x"00000001"; rf_b <= x"00000002";
    ex2_rd <= "010"; ex2_data <= x"00000055"; ex2_ready <= '1';
    wb_rd <= "001"; wb_data <= x"00000030"; wb_ready <= '1';
    wait for 1 ns;
    assert fwd_a = x"00000030" and fwd_b = x"00000055" and
           store_data = x"00000055" and alu_result = x"00000085" and operands_ready = '1'
      report "EX2 B / WB A selection mismatch" severity failure;

    ex2_valid <= '0'; wb_rd <= "010"; wb_data <= x"00000123";
    wait for 1 ns;
    assert fwd_b = x"00000123" and store_data = x"00000123" and alu_result = x"00000124"
      report "WB operand/store path mismatch" severity failure;

    ex2_valid <= '1'; ex2_rd <= "010"; ex2_data <= x"00000055";
    rf_a <= x"00000030"; alu_src2_imm <= '1'; w2 <= x"00000100";
    wait for 1 ns;
    assert fwd_b = x"00000055" and store_data = x"00000055" and alu_result = x"00000130"
      report "Immediate did not bypass forwarded B or store data changed" severity failure;

    -- Phase 1 recovers F1 from older producers, ignoring its own phase-0 write.
    alu_src2_imm <= '0'; is_swap <= '1'; swap_phase <= '1';
    use_a <= '0'; use_b <= '0'; src_a_id <= "001";
    rf_a <= x"00001111"; rf_b <= x"00000001";
    ex1_valid <= '1'; ex1_regwrite <= '1'; ex1_rd <= "001";
    ex1_ready <= '0'; ex1_data <= x"DEADBEEF";
    ex2_valid <= '1'; ex2_regwrite <= '1'; ex2_rd <= "001";
    ex2_ready <= '1'; ex2_data <= x"00002222";
    wb_valid <= '1'; wb_regwrite <= '1'; wb_rd <= "001";
    wb_ready <= '1'; wb_data <= x"00003333";
    wait for 1 ns;
    assert fwd_a = x"00002222" and alu_result = x"00002223" and operands_ready = '1'
      report "SWAP phase 1 selected its own write" severity failure;
    ex2_ready <= '0';
    wait for 1 ns;
    assert fwd_a = x"00002222" and operands_ready = '0'
      report "SWAP ignored an unready older producer" severity failure;
    ex2_valid <= '0';
    wait for 1 ns;
    assert fwd_a = x"00003333" and operands_ready = '1'
      report "SWAP phase 1 WB recovery mismatch" severity failure;
    wb_valid <= '0';
    wait for 1 ns;
    assert fwd_a = x"00001111" and operands_ready = '1'
      report "SWAP phase 1 RF recovery mismatch" severity failure;
    report "PASS EX1 forwarding and SWAP recovery 10 cases" severity note;
    wait;
  end process;
end architecture test;