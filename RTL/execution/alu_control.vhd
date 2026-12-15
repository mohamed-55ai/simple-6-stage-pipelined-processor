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
