library ieee;
use ieee.std_logic_1164.all;

entity swap_temp is
  port (
    clk          : in  std_logic;
    rst          : in  std_logic;
    capture      : in  std_logic; -- live phase-0 EX1 fire
    phase1_use   : in  std_logic;
    phase1_fire  : in  std_logic;
    kill         : in  std_logic;
    original_a   : in  std_logic_vector(31 downto 0);
    temp_value   : out std_logic_vector(31 downto 0);
    temp_valid   : out std_logic
  );
end entity swap_temp;

architecture rtl of swap_temp is
  signal temp_q : std_logic_vector(31 downto 0) := (others => '0');
  signal valid_q : std_logic := '0';
begin
  temp_value <= temp_q;
  temp_valid <= valid_q;
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or kill = '1' then
        valid_q <= '0';
      elsif capture = '1' then
        temp_q <= original_a;
        valid_q <= '1';
      elsif phase1_use = '1' and phase1_fire = '1' then
        valid_q <= '0';
      end if;
    end if;
  end process;
end architecture rtl;
