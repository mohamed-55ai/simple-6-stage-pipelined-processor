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
  generic (
    g_has_shifter : boolean := true
  );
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
    if g_has_shifter and (operation = ALU_SHL or operation = ALU_SHR) then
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


library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

-- Load-first multi-cycle 4-bit/cycle iterative shifter.
-- Cycle 0 loads operand_a (no reset on reg_val so Quartus maps sload + single 6-LUT shift).
-- Counts 0, 32, and >32 complete in 1 cycle with no stall; counts 1..31 take 2 + (n/4) + (n mod 4) cycles.
entity iter_shifter is
  port (
    clk             : in  std_logic;
    reset           : in  std_logic;
    flush           : in  std_logic;
    downstream_hold : in  std_logic;
    active          : in  std_logic;
    is_shl          : in  std_logic;
    operand_a       : in  word_t;
    shift_amount    : in  word_t;
    busy            : out std_logic;
    running_out     : out std_logic;
    result          : out word_t;
    flag_c          : out std_logic
  );
end entity iter_shifter;

architecture rtl of iter_shifter is
  signal reg_val : unsigned(31 downto 0) := (others => '0');
  signal reg_rem : unsigned(4 downto 0)  := (others => '0');
  signal reg_c   : std_logic := '0';
  signal running : std_logic := '0';
begin
  comb : process (reg_val, reg_rem, reg_c, running,
                  reset, flush, active, is_shl, operand_a, shift_amount)
    variable start_iter : boolean;
    variable eq_32      : boolean;
  begin
    start_iter := (shift_amount(31 downto 5) = x"000000" & "000") and
                  (shift_amount(4 downto 0) /= "00000");
    eq_32 := (shift_amount(31 downto 6) = x"000000" & "00") and
             (shift_amount(5) = '1') and
             (shift_amount(4 downto 0) = "00000");

    if reset = '1' or flush = '1' or active = '0' then
      busy <= '0';
    elsif (running = '0' and start_iter) or (running = '1' and reg_rem /= "00000") then
      busy <= '1';
    else
      busy <= '0';
    end if;

    running_out <= running;
    result      <= std_logic_vector(reg_val);

    if running = '1' then
      flag_c <= reg_c;
    elsif eq_32 then
      if is_shl = '1' then
        flag_c <= operand_a(0);
      else
        flag_c <= operand_a(31);
      end if;
    else
      flag_c <= '0';
    end if;
  end process comb;

  seq : process (clk)
    variable start_iter : boolean;
  begin
    if rising_edge(clk) then
      start_iter := (shift_amount(31 downto 5) = x"000000" & "000") and
                    (shift_amount(4 downto 0) /= "00000");

      -- Control registers (with reset/flush)
      if reset = '1' or flush = '1' or active = '0' then
        running <= '0';
        reg_rem <= (others => '0');
      elsif running = '0' then
        if start_iter then
          reg_rem <= unsigned(shift_amount(4 downto 0));
          reg_c   <= '0';
          running <= '1';
        end if;
      elsif reg_rem /= "00000" then
        if reg_rem(4 downto 2) /= "000" then
          if is_shl = '1' then
            reg_c <= reg_val(28);
          else
            reg_c <= reg_val(3);
          end if;
          reg_rem <= reg_rem - 4;
        else
          if is_shl = '1' then
            reg_c <= reg_val(31);
          else
            reg_c <= reg_val(0);
          end if;
          reg_rem <= reg_rem - 1;
        end if;
      elsif downstream_hold = '0' then
        running <= '0';
      end if;

      -- Datapath register (no reset so Quartus uses ALM sload + single 6-LUT shift + FF ena)
      if running = '0' then
        if active = '1' and reset = '0' and flush = '0' and start_iter then
          reg_val <= unsigned(operand_a);
        end if;
      elsif reg_rem /= "00000" then
        if reg_rem(4 downto 2) /= "000" then
          if is_shl = '1' then
            reg_val <= reg_val(27 downto 0) & "0000";
          else
            reg_val <= "0000" & reg_val(31 downto 4);
          end if;
        else
          if is_shl = '1' then
            reg_val <= reg_val(30 downto 0) & '0';
          else
            reg_val <= '0' & reg_val(31 downto 1);
          end if;
        end if;
      end if;
    end if;
  end process seq;
end architecture rtl;
