library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Word-addressed EA; addition wraps modulo 4096 and is not byte-scaled.
entity effective_address is
  port (
    base     : in  std_logic_vector(11 downto 0);
    offset   : in  std_logic_vector(11 downto 0);
    address  : out std_logic_vector(11 downto 0)
  );
end entity effective_address;

architecture rtl of effective_address is
begin
  address <= std_logic_vector(unsigned(base) + unsigned(offset));
end architecture rtl;
