library ieee;
use ieee.std_logic_1164.all;

entity tb_predictor is end entity;

architecture test of tb_predictor is
  signal clk, rst, complete, update_en, update_cond, actual : std_logic := '0';
  signal opcode : std_logic_vector(4 downto 0) := "10101";
  signal pc, seq_pc, target_pc : std_logic_vector(11 downto 0) := (others => '0');
  signal sv, st, dv, dt : std_logic;
  signal spc, dpc : std_logic_vector(11 downto 0);
begin
  static_dut : entity work.static_predictor
    port map (complete, opcode, seq_pc, target_pc, sv, st, spc);
  dynamic_dut : entity work.dynamic_predictor
    generic map (ENABLE_DYNAMIC => true, BHT_ENTRIES => 16)
    port map (clk, rst, complete, opcode, pc, seq_pc, target_pc,
      update_en, update_cond, pc, actual, dv, dt, dpc);
  clk <= not clk after 5 ns;
  process
  begin
    seq_pc <= x"102"; target_pc <= x"240"; pc <= x"100"; complete <= '0';
    wait for 1 ns;
    assert sv = '0' and st = '0' and spc = x"102"
      report "incomplete candidate predicted" severity failure;
    complete <= '1'; wait for 1 ns;
    assert sv = '1' and st = '0' and spc = x"102" and dv = '1' and dt = '0'
      report "conditional baseline prediction mismatch" severity failure;
    update_en <= '1'; update_cond <= '1'; actual <= '1';
    wait until rising_edge(clk); wait for 1 ns;
    assert dt = '1' and dpc = x"240" report "dynamic counter failed to predict taken" severity failure;
    opcode <= "11001"; wait for 1 ns;
    assert st = '1' and spc = x"240" and dt = '1' and dpc = x"240"
      report "CALL target prediction mismatch" severity failure;
    report "tb_predictor completed" severity note;
    wait;
  end process;
end architecture test;
