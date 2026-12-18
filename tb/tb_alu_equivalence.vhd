library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

entity tb_alu_equivalence is end;
architecture test of tb_alu_equivalence is
  signal a, b, shift_amount, result : word_t := (others => '0');
  signal op : alu_op_t := ALU_NOP;
  signal z, n, c : std_logic;
  signal ex1_shift_a, ex1_shift_count, ex1_shift_result : word_t := (others => '0');
  signal ex1_shift_op : alu_op_t := ALU_SHL;
  signal ex1_shift_flags : std_logic_vector(2 downto 0);
  signal ex1_carry_enable : std_logic;
begin
  dut : entity work.alu port map (a, b, shift_amount, op, result, z, n, c);
  ex1_shift_dut : entity work.ex1_stage
    port map (
      clk => '0', rst => '0', is_swap => '0', swap_phase => '0',
      temp_capture => '0', temp_phase1_fire => '0', older_kill => '0',
      src_a_id => "000", src_b_id => "000", use_a => '0', use_b => '0',
      rf_a => ex1_shift_a, rf_b => x"00000000",
      ex1_valid => '0', ex1_regwrite => '0', ex1_rd => "000",
      ex1_ready => '0', ex1_data => x"00000000",
      ex2_valid => '0', ex2_regwrite => '0', ex2_rd => "000",
      ex2_ready => '0', ex2_data => x"00000000",
      wb_valid => '0', wb_regwrite => '0', wb_rd => "000",
      wb_ready => '0', wb_data => x"00000000",
      alu_op => ex1_shift_op, alu_src2_imm => '1', en_c => '1',
      is_shift => '1', w2 => ex1_shift_count,
      fwd_a => open, fwd_b => open, base => open, store_data => open,
      alu_result => ex1_shift_result, alu_flags => ex1_shift_flags,
      en_c_eff => ex1_carry_enable, operands_ready => open
    );
  process
    type words is array(natural range <>) of word_t;
    constant edges : words := (x"00000000", x"00000001", x"FFFFFFFF", x"7FFFFFFF",
      x"80000000", x"AAAAAAAA", x"55555555", x"00000020", x"00000021", x"FFFFFFFE");
    constant shift_counts : words := (x"00000000", x"00000001", x"0000001F",
      x"00000020", x"00000021", x"00000040", x"00010000", x"7FFFFFFF", x"FFFFFFFF");
    constant shift_data : words := (x"00000001", x"FFFFFFFF", x"80000001", x"A5C3F00F");
    variable seed : unsigned(31 downto 0) := x"1234ABCD";
    variable x, y : word_t;
    procedure check(fn : alu_op_t; lhs, rhs : word_t) is
      variable expected : word_t := (others => '0');
      variable carry : std_logic := '0';
      variable count : natural;
    begin
      a <= lhs; b <= rhs; shift_amount <= rhs; op <= fn;
      case fn is
        when ALU_INC =>
          expected := std_logic_vector(unsigned(lhs) + 1);
          if lhs = x"FFFFFFFF" then carry := '1'; end if;
        when ALU_ADD =>
          expected := std_logic_vector(unsigned(lhs) + unsigned(rhs));
          if unsigned(expected) < unsigned(lhs) then carry := '1'; end if;
        when ALU_SUB =>
          expected := std_logic_vector(unsigned(lhs) - unsigned(rhs));
          if unsigned(lhs) < unsigned(rhs) then carry := '1'; end if;
        when ALU_SHL | ALU_SHR =>
          if unsigned(rhs) <= 32 then
            count := to_integer(unsigned(rhs));
            expected := lhs;
            for i in 1 to count loop
              if fn = ALU_SHL then
                carry := expected(31); expected := expected(30 downto 0) & '0';
              else
                carry := expected(0); expected := '0' & expected(31 downto 1);
              end if;
            end loop;
          end if;
        when ALU_PASS_A => expected := lhs;
        when ALU_PASS_B => expected := rhs;
        when ALU_NOT => expected := not lhs;
        when ALU_AND => expected := lhs and rhs;
        when ALU_SETC => expected := lhs; carry := '1';
        when others => null;
      end case;
      wait for 1 ns;
      assert result = expected and c = carry and n = expected(31) and
        ((z = '1' and expected = x"00000000") or (z = '0' and expected /= x"00000000"))
        report "ALU mismatch " & to_hstring(fn) & " " & to_hstring(lhs) & " " & to_hstring(rhs)
        severity failure;
    end procedure;
    procedure check_shift_direct(fn : alu_op_t; lhs, operand_rhs, count_value : word_t) is
      variable expected : word_t := (others => '0');
      variable carry : std_logic := '0';
      variable count : natural;
    begin
      a <= lhs; b <= operand_rhs; shift_amount <= count_value; op <= fn;
      if unsigned(count_value) <= 32 then
        count := to_integer(unsigned(count_value));
        expected := lhs;
        for i in 1 to count loop
          if fn = ALU_SHL then
            carry := expected(31); expected := expected(30 downto 0) & '0';
          else
            carry := expected(0); expected := '0' & expected(31 downto 1);
          end if;
        end loop;
      end if;
      wait for 1 ns;
      assert result = expected and c = carry and n = expected(31) and
        ((z = '1' and expected = x"00000000") or (z = '0' and expected /= x"00000000"))
        report "direct W2 shift mismatch " & to_hstring(fn) & " data=" & to_hstring(lhs) &
               " operand_b=" & to_hstring(operand_rhs) & " count=" & to_hstring(count_value)
        severity failure;
    end procedure;
    procedure check_ex1_shift(fn : alu_op_t; lhs, count_value, expected : word_t;
                              carry_value, carry_enable : std_logic) is
    begin
      ex1_shift_a <= lhs; ex1_shift_count <= count_value; ex1_shift_op <= fn;
      wait for 1 ns;
      assert ex1_shift_result = expected and ex1_shift_flags(2) = carry_value and
             ex1_carry_enable = carry_enable
        report "EX1 shift/carry-enable mismatch " & to_hstring(fn) & " data=" &
               to_hstring(lhs) & " count=" & to_hstring(count_value)
        severity failure;
    end procedure;
  begin
    for i in edges'range loop
      for j in edges'range loop
        for k in 0 to 15 loop
          check(std_logic_vector(to_unsigned(k, 4)), edges(i), edges(j));
        end loop;
      end loop;
    end loop;
    for i in 0 to 1023 loop
      seed := seed xor shift_left(seed, 13);
      seed := seed xor shift_right(seed, 17);
      seed := seed xor shift_left(seed, 5);
      x := std_logic_vector(seed);
      y := std_logic_vector(seed(14 downto 0) & seed(31 downto 15));
      check(ALU_ADD, x, y);
      check(ALU_SUB, x, y);
      check(ALU_INC, x, y);
      check(ALU_SHL, x, std_logic_vector(to_unsigned(i mod 65, 32)));
      check(ALU_SHR, x, std_logic_vector(to_unsigned(i mod 65, 32)));
    end loop;
    for i in shift_data'range loop
      for j in shift_counts'range loop
        check_shift_direct(ALU_SHL, shift_data(i), not shift_counts(j), shift_counts(j));
        check_shift_direct(ALU_SHR, shift_data(i), not shift_counts(j), shift_counts(j));
      end loop;
    end loop;
    a <= x"00000007"; b <= x"00000005"; shift_amount <= x"FFFFFFFF"; op <= ALU_ADD;
    wait for 1 ns;
    assert result = x"0000000C" and c = '0'
      report "non-shift ALU operation did not retain Operand-B data" severity failure;
    check_ex1_shift(ALU_SHL, x"80000001", x"00000000", x"80000001", '0', '0');
    check_ex1_shift(ALU_SHL, x"80000001", x"00000001", x"00000002", '1', '1');
    check_ex1_shift(ALU_SHR, x"80000001", x"0000001F", x"00000001", '0', '1');
    check_ex1_shift(ALU_SHL, x"00000001", x"00000020", x"00000000", '1', '1');
    check_ex1_shift(ALU_SHR, x"80000000", x"00000020", x"00000000", '1', '1');
    check_ex1_shift(ALU_SHL, x"80000001", x"00000021", x"00000000", '0', '1');
    check_ex1_shift(ALU_SHR, x"80000001", x"FFFFFFFF", x"00000000", '0', '1');
    report "PASS tb_shift_w2_boundaries" severity note;
    report "PASS tb_alu_equivalence 6720 vectors" severity note;
    wait;
  end process;
end architecture;
