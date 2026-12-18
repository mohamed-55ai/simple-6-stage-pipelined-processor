library ieee;
use ieee.std_logic_1164.all;

-- Member 4 Option B: sample IN in EX1 and freeze it while EX1 is held.
entity input_interface is
  port (
    clk, reset, ex1_valid, io_read, ex1_older_kill, ex1_advance : in std_logic;
    in_port : in std_logic_vector(31 downto 0);
    input_data : out std_logic_vector(31 downto 0)
  );
end entity input_interface;

architecture rtl of input_interface is
  signal sample_data : std_logic_vector(31 downto 0) := (others => '0');
  signal sample_done : std_logic := '0';
begin
  -- This is an internal payload bus. EX1/EX2 valid and the MEM controls
  -- protect every consumer, so don't gate 32 data bits with reset/kill/valid.
  input_data <= sample_data when sample_done = '1' else in_port;
  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' or ex1_older_kill = '1' or ex1_valid = '0' or io_read = '0' or ex1_advance = '1' then
        sample_done <= '0';
      elsif sample_done = '0' then
        sample_data <= in_port;
        sample_done <= '1';
      end if;
    end if;
  end process;
end architecture rtl;
