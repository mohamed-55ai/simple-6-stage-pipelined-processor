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
  function reverse_bits(value : word_t) return word_t is
    variable reversed : word_t;
  begin
    for i in value'range loop
      reversed(i) := value(value'high - i);
    end loop;
    return reversed;
  end function;
begin
  process (operand_a, operand_b, operation)
    variable a_u       : unsigned(31 downto 0);
    variable b_u       : unsigned(31 downto 0);
    variable rhs       : unsigned(31 downto 0);
    variable carry_in  : unsigned(0 downto 0);
    variable wide_sum  : unsigned(32 downto 0);
    variable r         : std_logic_vector(31 downto 0);
    variable c         : std_logic;
    variable shift_input : word_t;
    variable shifted     : unsigned(32 downto 0);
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
      when ALU_SHL | ALU_SHR =>
        -- Shift the extra low zero along with the word. Bit 0 catches
        -- the last bit shifted out, including for a count of exactly 32.
        if b_u <= 32 then
          shift_input := operand_a;
          if operation = ALU_SHL then shift_input := reverse_bits(operand_a); end if;
          shifted := shift_right(unsigned(shift_input & '0'), to_integer(b_u(5 downto 0)));
          r := std_logic_vector(shifted(32 downto 1));
          if operation = ALU_SHL then r := reverse_bits(r); end if;
          c := shifted(0);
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
