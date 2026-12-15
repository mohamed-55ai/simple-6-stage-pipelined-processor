library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Typed EX2/MEM boundary. Flush/reset beat load; a replacement load beats consume.
entity ex2_mem_register is
  port (
    clk, rst, flush, load, consume, valid_in : in std_logic;
    data_in  : in ex2_mem_t;
    data_out : out ex2_mem_t
  );
end entity ex2_mem_register;

architecture rtl of ex2_mem_register is
  signal q : ex2_mem_t := EX2_MEM_BUBBLE;
begin
  data_out <= q;
  process (clk)
    variable next_q : ex2_mem_t;
  begin
    if rising_edge(clk) then
      if rst = '1' or flush = '1' then
        q <= EX2_MEM_BUBBLE;
      elsif load = '1' then
        next_q := data_in;
        next_q.valid := valid_in;
        q <= next_q;
      elsif consume = '1' then
        q <= EX2_MEM_BUBBLE;
      end if;
    end if;
  end process;
end architecture rtl;
