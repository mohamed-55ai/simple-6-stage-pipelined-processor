library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

-- Combinational 32-bit ALU. CCR writes are controlled outside this block.
entity alu is
  port (
    operand_a : in  std_logic_vector(31 downto 0);
    operand_b : in  std_logic_vector(31 downto 0);
    operation : in  std_logic_vector(3 downto 0);
    result    : out std_logic_vector(31 downto 0);
    flag_z    : out std_logic;
    flag_n    : out std_logic;
    flag_c    : out std_logic
  );
end entity alu;

architecture rtl of alu is
begin
  process (operand_a, operand_b, operation)
    variable a_u       : unsigned(31 downto 0);
    variable b_u       : unsigned(31 downto 0);
    variable rhs       : unsigned(31 downto 0);
    variable carry_in  : unsigned(0 downto 0);
    variable wide_sum  : unsigned(32 downto 0);
    variable r         : std_logic_vector(31 downto 0);
    variable c         : std_logic;
    variable count_u   : unsigned(31 downto 0);
    variable count_n   : natural;
  begin
    a_u := unsigned(operand_a);
    b_u := unsigned(operand_b);
    r := (others => '0');
    c := '0';
    case operation is
      when ALU_PASS_A => r := operand_a;                         -- PASS_A
      when ALU_PASS_B => r := operand_b;                         -- PASS_B
      when ALU_NOT => r := not operand_a;                    -- NOT_A
      when ALU_INC | ALU_ADD | ALU_SUB =>
        -- INC = A + 0 + 1. SUB/CMP = A + not B + 1.
        rhs := b_u;
        carry_in := "0";
        if operation = ALU_INC then
          rhs := (others => '0');
          carry_in := "1";
        elsif operation = ALU_SUB then
          rhs := not b_u;
          carry_in := "1";
        end if;
        wide_sum := ('0' & a_u) + ('0' & rhs) + carry_in;
        r := std_logic_vector(wide_sum(31 downto 0));
        c := wide_sum(32);
        if operation = ALU_SUB then c := not c; end if; -- C denotes borrow
      when ALU_AND => r := operand_a and operand_b;           -- AND
      when ALU_SHL =>                                         -- logical SHL
        count_u := unsigned(operand_b);
        if count_u = to_unsigned(0, 32) then
          r := operand_a;
        elsif count_u < to_unsigned(32, 32) then
          count_n := to_integer(count_u(4 downto 0));
          r := std_logic_vector(shift_left(a_u, count_n));
          c := operand_a(32 - count_n);
        elsif count_u = to_unsigned(32, 32) then
          r := (others => '0'); c := operand_a(0);
        else
          r := (others => '0'); c := '0';
        end if;
      when ALU_SHR =>                                         -- logical SHR
        count_u := unsigned(operand_b);
        if count_u = to_unsigned(0, 32) then
          r := operand_a;
        elsif count_u < to_unsigned(32, 32) then
          count_n := to_integer(count_u(4 downto 0));
          r := std_logic_vector(shift_right(a_u, count_n));
          c := operand_a(count_n - 1);
        elsif count_u = to_unsigned(32, 32) then
          r := (others => '0'); c := operand_a(31);
        else
          r := (others => '0'); c := '0';
        end if;
      when ALU_SETC =>                                         -- SETC
        r := operand_a; c := '1';
      when others => null;                                  -- NOP/illegal
    end case;
    result <= r;
    if r = x"00000000" then flag_z <= '1'; else flag_z <= '0'; end if;
    flag_n <= r(31);
    flag_c <= c;
  end process;
end architecture rtl;
