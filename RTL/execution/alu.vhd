library ieee;
use ieee.std_logic_1164.all;

-- Illegal opcodes select NOP.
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
    shift_amount : in std_logic_vector(31 downto 0);
    operation : in  std_logic_vector(3 downto 0);
    result    : out std_logic_vector(31 downto 0);
    flag_z    : out std_logic;
    flag_n    : out std_logic;
    flag_c    : out std_logic
  );
end entity alu;

architecture rtl of alu is
begin
  process (operand_a, operand_b, shift_amount, operation)
    variable a_u       : unsigned(31 downto 0);
    variable b_u       : unsigned(31 downto 0);
    variable shift_u   : unsigned(31 downto 0);
    variable lhs, rhs : unsigned(31 downto 0);
    variable carry_in  : unsigned(0 downto 0);
    variable wide_sum  : unsigned(32 downto 0);
    variable r         : std_logic_vector(31 downto 0);
    variable c         : std_logic;
    variable shifted : unsigned(33 downto 0);
  begin
    a_u := unsigned(operand_a);
    b_u := unsigned(operand_b);
    shift_u := unsigned(shift_amount);
    r := (others => '0');
    c := '0';
    if operation = ALU_SHL or operation = ALU_SHR then
      -- Each stage selects unchanged, left or right. Extra bits at
      -- both ends retain the last bit shifted out, including count 0.
      shifted := '0' & a_u & '0';
      for i in 0 to 4 loop
        if shift_u(i) = '1' then
          if operation = ALU_SHL then
            shifted := shift_left(shifted, 2**i);
          else
            shifted := shift_right(shifted, 2**i);
          end if;
        end if;
      end loop;
      if shift_u < 32 then
        r := std_logic_vector(shifted(32 downto 1));
        if operation = ALU_SHL then c := shifted(33); else c := shifted(0); end if;
      elsif shift_u = 32 then
        if operation = ALU_SHL then c := a_u(0); else c := a_u(31); end if;
      end if;
    else
      -- The adder passes a logic result unchanged when RHS and carry are zero.
      lhs := a_u;
      rhs := (others => '0');
      carry_in := "0";
      case operation is
        when ALU_PASS_A | ALU_SETC => null;
        when ALU_PASS_B => lhs := b_u;
        when ALU_NOT => lhs := not a_u;
        when ALU_AND => lhs := a_u and b_u;
        when ALU_INC => carry_in := "1";
        when ALU_ADD => rhs := b_u;
        when ALU_SUB => rhs := not b_u; carry_in := "1";
        when others => lhs := (others => '0');
      end case;
      wide_sum := ('0' & lhs) + ('0' & rhs) + carry_in;
      r := std_logic_vector(wide_sum(31 downto 0));
      c := wide_sum(32);
      if operation = ALU_SUB then c := not c; end if;
      if operation = ALU_SETC then c := '1'; end if;
    end if;
    result <= r;
    if r = x"00000000" then flag_z <= '1'; else flag_z <= '0'; end if;
    flag_n <= r(31);
    flag_c <= c;
  end process;
end architecture rtl;
