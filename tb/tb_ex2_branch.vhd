library ieee;
use ieee.std_logic_1164.all;

entity tb_ex2_branch is end entity;

architecture test of tb_ex2_branch is
  signal clk, rst, fire, kill : std_logic := '0';
  signal base, offset, ea : std_logic_vector(11 downto 0) := (others => '0');
  signal bt : std_logic_vector(1 downto 0) := "00";
  signal pv : std_logic := '0';
  signal target_pc, seq_pc, pred_pc, redir_pc, correct_pc : std_logic_vector(11 downto 0) := (others => '0');
  signal ccr_in : std_logic_vector(3 downto 0) := (others => '0');
  signal taken, resolved, redirect : std_logic;
  signal flags : std_logic_vector(3 downto 0);
begin
  ea_dut : entity work.effective_address port map (base, offset, ea);
  branch_dut : entity work.branch_resolution port map (
    branch_type => bt, target_pc => target_pc, seq_pc => seq_pc,
    pred_pc => pred_pc, pred_valid => pv, ccr => ccr_in,
    ex2_fire => fire, older_kill => kill, correct_next_pc => correct_pc,
    actual_taken => taken, branch_resolved => resolved,
    redirect_valid => redirect, redirect_pc => redir_pc);
  ccr_dut : entity work.ccr port map (
    clk, rst, fire, kill, "000", '0', '0', '0', bt, taken,
    '0', "0000", flags);

  clk <= not clk after 5 ns;
  process
  begin
    base <= x"002"; offset <= x"FFC"; wait for 1 ns;
    assert ea = x"FFE" report "EA negative offset mismatch" severity failure;
    base <= x"FFF"; offset <= x"001"; wait for 1 ns;
    assert ea = x"000" report "EA modulo wrap mismatch" severity failure;
    bt <= "01"; ccr_in <= "0001"; target_pc <= x"240"; seq_pc <= x"102";
    pred_pc <= x"102"; pv <= '1'; fire <= '1'; wait for 1 ns;
    assert taken = '1' and correct_pc = x"240" and redirect = '1'
      report "taken JZ correction mismatch" severity failure;
    kill <= '1'; wait for 1 ns;
    assert resolved = '0' and redirect = '0' report "older kill did not suppress branch" severity failure;
    kill <= '0'; rst <= '1'; wait until rising_edge(clk); wait for 1 ns;
    assert flags = "0000" report "CCR reset mismatch" severity failure;
    rst <= '0'; fire <= '0';
    report "tb_ex2_branch completed" severity note;
    wait;
  end process;
end architecture test;
