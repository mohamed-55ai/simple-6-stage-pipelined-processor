library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity recovery_select is
    port (
        reset          : in  std_logic;
        wb_rec_valid   : in  std_logic;
        wb_rec_target  : in  addr_t;
        mem_rec_valid  : in  std_logic;
        mem_rec_target : in  addr_t;
        ex2_rec_valid  : in  std_logic;
        ex2_rec_target : in  addr_t;

        rec_valid      : out std_logic;
        rec_target     : out addr_t;
        rec_src        : out rec_src_t;
        mem_suppressed : out std_logic;   -- MEM proposal killed by older WB event
        ex2_suppressed : out std_logic    -- EX2 proposal killed by an older winner
    );
end entity recovery_select;

architecture rtl of recovery_select is
begin
    process (reset, wb_rec_valid, wb_rec_target, mem_rec_valid,
             mem_rec_target, ex2_rec_valid, ex2_rec_target)
    begin
        rec_valid      <= '0';
        rec_target     <= (others => '0');
        rec_src        <= REC_NONE;
        mem_suppressed <= '0';
        ex2_suppressed <= '0';

        if reset = '1' then
            rec_src <= REC_RESET;           -- no normal-work winner during reset
        elsif wb_rec_valid = '1' then
            rec_valid  <= '1';
            rec_target <= wb_rec_target;
            rec_src    <= REC_WB;
            mem_suppressed <= mem_rec_valid;
            ex2_suppressed <= ex2_rec_valid;
        elsif mem_rec_valid = '1' then
            rec_valid  <= '1';
            rec_target <= mem_rec_target;
            rec_src    <= REC_MEM;
            ex2_suppressed <= ex2_rec_valid;
        elsif ex2_rec_valid = '1' then
            rec_valid  <= '1';
            rec_target <= ex2_rec_target;
            rec_src    <= REC_EX2;
        end if;
    end process;
end architecture rtl;