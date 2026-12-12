library ieee;
use ieee.std_logic_1164.all;

-- Payload-generic register primitive for execution boundaries. Member 2 owns
-- the shared record package; this avoids inventing duplicate record layouts.
-- Bind WIDTH to the published record width or replace with its record type.
entity enabled_register is
  generic (WIDTH : positive := 1);
  port (
    clk           : in  std_logic;
    rst           : in  std_logic;
    flush         : in  std_logic;
    load          : in  std_logic;
    consume       : in  std_logic;
    valid_in      : in  std_logic;
    payload_in    : in  std_logic_vector(WIDTH-1 downto 0);
    valid_out     : out std_logic;
    payload_out   : out std_logic_vector(WIDTH-1 downto 0)
  );
end entity enabled_register;

architecture rtl of enabled_register is
  signal valid_q : std_logic := '0';
  signal payload_q : std_logic_vector(WIDTH-1 downto 0);
begin
  valid_out <= valid_q;
  payload_out <= payload_q;
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or flush = '1' then
        valid_q <= '0';
      elsif load = '1' then
        payload_q <= payload_in;
        valid_q <= valid_in;
      elsif consume = '1' then
        valid_q <= '0';
      end if;
    end if;
  end process;
end architecture rtl;
