library ieee;
use ieee.std_logic_1164.all;

entity tb_alu_forward is end entity;

architecture test of tb_alu_forward is
  signal a, b, r : std_logic_vector(31 downto 0) := (others => '0');
  signal op : std_logic_vector(3 downto 0) := "0000";
  signal z, n, c : std_logic;
  signal src_a, src_b, rd1, rd2, rdw : std_logic_vector(2 downto 0) := "000";
  signal use_a, use_b : std_logic := '1';
  signal rf_a, rf_b, d1, d2, dw, fa, fb : std_logic_vector(31 downto 0) := (others => '0');
  signal v1, w1, ready1, v2, w2, ready2, vw, ww, readyw : std_logic := '0';
  signal sa, sb : std_logic_vector(1 downto 0);
  signal ra, rb : std_logic;
begin
  dut_alu : entity work.alu port map (a, b, op, r, z, n, c);
  dut_fwd : entity work.forwarding_unit port map (
    src_a, src_b, use_a, use_b, rf_a, rf_b,
    v1, w1, rd1, ready1, d1, v2, w2, rd2, ready2, d2,
    vw, ww, rdw, readyw, dw, fa, fb, sa, sb, ra, rb);

  process
  begin
    a <= x"FFFFFFFF"; b <= x"00000001"; op <= "0101";
    wait for 10 ns;
    assert r = x"00000000" and z = '1' and n = '0' and c = '1'
      report "ADD wrap/carry mismatch" severity failure;
    a <= x"00000003"; b <= x"00000005"; op <= "0110";
    wait for 10 ns;
    assert r = x"FFFFFFFE" and c = '1' report "SUB borrow mismatch" severity failure;
    a <= x"00000001"; b <= x"00000020"; op <= "1000";
    wait for 10 ns;
    assert r = x"00000000" and c = '1' report "SHL 32 mismatch" severity failure;
    src_a <= "010"; src_b <= "010"; rf_a <= x"00000011"; rf_b <= x"00000011";
    rd1 <= "010"; d1 <= x"00000022"; v1 <= '1'; w1 <= '1'; ready1 <= '1';
    rd2 <= "010"; d2 <= x"00000033"; v2 <= '1'; w2 <= '1'; ready2 <= '0';
    wait for 10 ns;
    assert fa = x"00000022" and ra = '1' and sa = "01"
      report "youngest ready producer was not selected" severity failure;
    ready1 <= '0'; wait for 10 ns;
    assert ra = '0' and sa = "01" report "newest unready match did not block older producer" severity failure;
    report "tb_alu_forward completed" severity note;
    wait;
  end process;
end architecture test;
