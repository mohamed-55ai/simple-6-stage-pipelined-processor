library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Typed EX1/EX2 boundary. Flush/reset beat load; a replacement load beats consume.
entity ex1_ex2_register is
  port (
    clk, rst, flush, load, consume, valid_in : in std_logic;
    data_in  : in ex1_ex2_t;
    data_out : out ex1_ex2_t
  );
end entity ex1_ex2_register;

architecture rtl of ex1_ex2_register is
  signal q : ex1_ex2_t := EX1_EX2_BUBBLE;
begin
  data_out <= q;
  process (clk)
    variable next_q : ex1_ex2_t;
  begin
    if rising_edge(clk) then
      if rst = '1' or flush = '1' then
        q <= EX1_EX2_BUBBLE;
      elsif load = '1' then
        next_q := data_in;
        next_q.valid := valid_in;
        q <= next_q;
      elsif consume = '1' then
        q <= EX1_EX2_BUBBLE;
      end if;
    end if;
  end process;
end architecture rtl;
