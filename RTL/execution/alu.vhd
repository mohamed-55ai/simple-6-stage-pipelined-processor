library ieee;
use ieee.std_logic_1164.all;

-- Member 3 ALU decoder. The numeric op encodings below mirror the current
-- CONTROL_TABLE.md proposal; replace this port with isa_pkg.alu_op_t once M2
-- publishes the shared package. See the package/encoding coordination note.
entity alu_control is
  port (
    alu_op       : in  std_logic_vector(3 downto 0);
    alu_function : out std_logic_vector(3 downto 0)
  );
end entity alu_control;

architecture rtl of alu_control is
begin
  process (alu_op)
  begin
    -- Safe default is NOP. ALU operation encodings: 0 NOP, 1 PASS_A,
    -- 2 PASS_B, 3 NOT_A, 4 INC_A, 5 ADD, 6 SUB, 7 AND, 8 SHL,
    -- 9 SHR, A SETC. Other values do not cause an architectural write.
    alu_function <= "0000";
    case alu_op is
      when "0000" => alu_function <= "0000";
      when "0001" => alu_function <= "0001";
      when "0010" => alu_function <= "0010";
      when "0011" => alu_function <= "0011";
      when "0100" => alu_function <= "0100";
      when "0101" => alu_function <= "0101";
      when "0110" => alu_function <= "0110";
      when "0111" => alu_function <= "0111";
      when "1000" => alu_function <= "1000";
      when "1001" => alu_function <= "1001";
      when "1010" => alu_function <= "1010";
      when others => null;
    end case;
  end process;
end architecture rtl;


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
    variable factor : unsigned(31 downto 0);
    variable product : unsigned(63 downto 0);
    variable index : unsigned(4 downto 0);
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
        -- For n in 1..32, use A * 2**(n-1) or A * 2**(32-n).
        -- Adjacent product bits give carry, including n = 32.
        if b_u = 0 then
          r := operand_a;
        elsif b_u <= 32 then
          -- The low five bits wrap 32 to zero. Subtracting one
          -- gives 0..31 for SHL. Its five-bit complement is 32-n.
          index := b_u(4 downto 0) - 1;
          if operation = ALU_SHR then index := not index; end if;
          factor := (others => '0');
          factor(to_integer(index)) := '1';
          product := a_u * factor;
          if operation = ALU_SHL then
            r := std_logic_vector(product(30 downto 0)) & '0';
          else
            r := std_logic_vector(product(63 downto 32));
          end if;
          c := product(31);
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
