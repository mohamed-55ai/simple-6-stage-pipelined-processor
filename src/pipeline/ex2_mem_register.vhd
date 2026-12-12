library ieee;
use ieee.std_logic_1164.all;

-- Generic shell pending publication of work.isa_pkg record declarations.
-- WIDTH must equal the shared ex2_mem_t width chosen by Member 2.
entity ex2_mem_register is
  generic (WIDTH : positive := 1);
  port (
    clk, rst, flush, load, consume, valid_in : in std_logic;
    data_in  : in  std_logic_vector(WIDTH-1 downto 0);
    valid_out : out std_logic;
    data_out : out std_logic_vector(WIDTH-1 downto 0)
  );
end entity ex2_mem_register;

architecture rtl of ex2_mem_register is
begin
  stage_reg : entity work.enabled_register
    generic map (WIDTH => WIDTH)
    port map (clk, rst, flush, load, consume, valid_in, data_in, valid_out, data_out);
end architecture rtl;
