library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

entity tb_alu_equivalence is end;
architecture test of tb_alu_equivalence is
  signal a, b, result : word_t := (others => '0');
  signal op : alu_op_t := ALU_NOP;
  signal z, n, c : std_logic;
begin
  dut : entity work.alu port map (a, b, op, result, z, n, c);
  process
    type words is array(natural range <>) of word_t;
    constant edges : words := (x"00000000", x"00000001", x"FFFFFFFF", x"7FFFFFFF",
      x"80000000", x"AAAAAAAA", x"55555555", x"00000020", x"00000021", x"FFFFFFFE");
    variable seed : unsigned(31 downto 0) := x"1234ABCD";
    variable x, y : word_t;
    procedure check(fn : alu_op_t; lhs, rhs : word_t) is
      variable expected : word_t := (others => '0');
      variable carry : std_logic := '0';
      variable count : natural;
    begin
      a <= lhs; b <= rhs; op <= fn;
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
    report "PASS tb_alu_equivalence 6720 vectors" severity note;
    wait;
  end process;
end architecture;
