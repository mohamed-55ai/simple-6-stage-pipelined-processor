library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- MEM/WB storage plus the separate one-shot completion bit.
--   Reset / directed Flush : Valid <= 0, committed <= 0
--   Load (replacement)     : payload <= d, committed <= 0 (old bit can never
--                            leak into the new occupant, even if the old one
--                            commits on the same edge)
--   Hold                   : payload retained (forwarding stays available);
--                            committed set when commit_now fires.
entity mem_wb_register is
    port (
        clk        : in  std_logic;
        reset      : in  std_logic;
        flush      : in  std_logic;
        load       : in  std_logic;
        d          : in  mem_wb_t;
        commit_now : in  std_logic;      -- WB_Commit event for current occupant
        q          : out mem_wb_t;
        committed  : out std_logic
    );
end entity mem_wb_register;

architecture rtl of mem_wb_register is
    signal r   : mem_wb_t := MEM_WB_BUBBLE;
    signal done : std_logic := '0';
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                r    <= MEM_WB_BUBBLE;
                done <= '0';
            elsif flush = '1' then
                r.valid <= '0';
                done    <= '0';
            elsif load = '1' then
                r    <= d;
                done <= '0';
            elsif commit_now = '1' then
                done <= '1';
            end if;
        end if;
    end process;
    q <= r;
    committed <= done;
end architecture rtl;