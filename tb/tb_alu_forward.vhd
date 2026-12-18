library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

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
  dut_alu : entity work.alu port map (a, b, b, op, r, z, n, c);
  dut_fwd : entity work.forwarding_unit port map (
    src_a, src_b, use_a, use_b, rf_a, rf_b,
    v1, w1, rd1, ready1, d1, v2, w2, rd2, ready2, d2,
    vw, ww, rdw, readyw, dw, fa, fb, sa, sb, ra, rb);

  process
    variable controls : std_logic_vector(10 downto 0);
    -- Build the expected word oldest first, allowing younger matches to override it.
    procedure check_port(src : std_logic_vector(2 downto 0); used : std_logic;
                         rf, actual : std_logic_vector(31 downto 0);
                         sel : std_logic_vector(1 downto 0); ready : std_logic) is
      variable data : std_logic_vector(31 downto 0) := rf;
      variable source : std_logic_vector(1 downto 0) := "00";
      variable available : std_logic := '1';
    begin
      if used = '1' then
        if vw = '1' and ww = '1' and rdw = src then
          data := dw; source := "11"; available := readyw;
        end if;
        if v2 = '1' and w2 = '1' and rd2 = src then
          data := d2; source := "10"; available := ready2;
        end if;
        if v1 = '1' and w1 = '1' and rd1 = src then
          data := d1; source := "01"; available := ready1;
        end if;
      end if;
      assert actual = data and sel = source and ready = available
        report "Forwarding mismatch on R" & integer'image(to_integer(unsigned(src))) &
               " controls=" & to_hstring(controls) severity failure;
    end procedure;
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
    -- R0 is writable. Exercise equal and distinct sources, including a
    -- third destination that matches neither source, for all control bits.
    src_a <= "000";
    rf_a <= x"0F0F0F0F"; rf_b <= x"F0F0F0F0";
    d1 <= x"AAAAAAAA"; d2 <= x"55555555"; dw <= x"12345678";
    for b_id in 0 to 1 loop
      src_b <= std_logic_vector(to_unsigned(b_id, 3));
      for pattern in 0 to 26 loop
        rd1 <= std_logic_vector(to_unsigned(pattern mod 3, 3));
        rd2 <= std_logic_vector(to_unsigned((pattern / 3) mod 3, 3));
        rdw <= std_logic_vector(to_unsigned(pattern / 9, 3));
        for mask in 0 to 2047 loop
          controls := std_logic_vector(to_unsigned(mask, controls'length));
          (use_a, use_b, v1, w1, ready1, v2, w2, ready2, vw, ww, readyw) <= controls;
          wait for 20 ps;
          check_port(src_a, use_a, rf_a, fa, sa, ra);
          check_port(src_b, use_b, rf_b, fb, sb, rb);
        end loop;
      end loop;
    end loop;
    report "PASS forwarding 110592 cases" severity note;
    report "tb_alu_forward completed" severity note;
    wait;
  end process;
end architecture test;
