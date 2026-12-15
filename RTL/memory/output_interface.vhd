library ieee;
use ieee.std_logic_1164.all;

entity output_interface is
    port (
        clk         : in  std_logic;
        reset       : in  std_logic;
        mem_valid   : in  std_logic;
        io_write    : in  std_logic;
        older_kill  : in  std_logic;
        mem_advance : in  std_logic;
        st_data     : in  std_logic_vector(31 downto 0);
        out_port    : out std_logic_vector(31 downto 0)
    );
end entity output_interface;

architecture rtl of output_interface is
    signal out_reg       : std_logic_vector(31 downto 0);
    signal out_done      : std_logic;
begin
    out_port <= out_reg;

    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                out_reg  <= (others => '0');
                out_done <= '0';
            elsif older_kill = '1' or mem_valid = '0' or io_write = '0' then
                out_done <= '0';
            elsif out_done = '0' then
                out_reg <= st_data;
                if mem_advance = '0' then
                    out_done <= '1';
                else
                    out_done <= '0';
                end if;
            elsif mem_advance = '1' then
                out_done <= '0';
            end if;
        end if;
    end process;
end architecture rtl;