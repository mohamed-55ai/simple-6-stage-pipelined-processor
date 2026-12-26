library ieee;
use ieee.std_logic_1164.all;

entity halt_control is
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        ifid_valid   : in  std_logic;
        id_is_hlt    : in  std_logic;
        older_kill   : in  std_logic;   -- selected recovery winner is valid
        wb_hlt_event : in  std_logic;

        stop_if      : out std_logic;
        early_halted : out std_logic;
        final_halted : out std_logic
    );
end entity halt_control;

architecture rtl of halt_control is
    signal early, final : std_logic := '0';
    signal live_set     : std_logic;
begin
    live_set <= ifid_valid and id_is_hlt and (not older_kill);

    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                early <= '0';
                final <= '0';
            else
                if older_kill = '1' then
                    early <= '0';          -- squashed wrong-path HLT
                elsif live_set = '1' then
                    early <= '1';
                end if;
                if wb_hlt_event = '1' then
                    final <= '1';          -- persists until reset
                end if;
            end if;
        end if;
    end process;

    stop_if      <= final or (early and (not older_kill)) or live_set;
    early_halted <= early;
    final_halted <= final;
end architecture rtl;