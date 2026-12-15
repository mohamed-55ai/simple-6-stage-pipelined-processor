library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity if_id_register is
  port (
    clk, reset, ifid_flush, packet_fire, id_consumes : in std_logic;
    candidate : in if_id_t;
    packet : out if_id_t
  );
end entity;

architecture rtl of if_id_register is
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if reset = '1' or ifid_flush = '1' then
        packet <= IF_ID_BUBBLE;
      elsif packet_fire = '1' then
        -- synthesis translate_off
        assert candidate.valid = '1' report "Incomplete packet on admission" severity failure;
        -- synthesis translate_on
        packet <= candidate;
      elsif id_consumes = '1' then
        packet.valid <= '0';
      end if;
    end if;
  end process;
end architecture;
