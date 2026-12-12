library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity swap_controller is
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        kill         : in  std_logic;   -- older recovery winner: cancel IF/ID
        ifid_valid   : in  std_logic;
        is_swap      : in  std_logic;   -- decoded SWAP (already valid-gated)
        issue_ok     : in  std_logic;   -- HDU: ID/EX1 can accept this cycle
        swap_phase   : out std_logic;
        micro_fire   : out std_logic;
        id_consumes  : out std_logic;
        swap_active  : out std_logic    -- between phase 0 and phase 1
    );
end entity swap_controller;

architecture rtl of swap_controller is
    signal phase : std_logic := SWAP_PHASE_0;
    signal fire  : std_logic;
begin
    fire <= ifid_valid and issue_ok and (not kill) and (not reset);

    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' or kill = '1' then
                phase <= SWAP_PHASE_0;
            elsif fire = '1' and is_swap = '1' then
                phase <= not phase;        -- 0 -> 1 -> 0
            end if;
        end if;
    end process;

    swap_phase  <= phase;
    micro_fire  <= fire;
    id_consumes <= fire when (is_swap = '0' or phase = SWAP_PHASE_1) else '0';
    swap_active <= phase;
end architecture rtl;