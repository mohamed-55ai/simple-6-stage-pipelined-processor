library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity id_ex1_register is
    port (
        clk   : in  std_logic;
        reset : in  std_logic;
        flush : in  std_logic;           -- directed instruction flush
        load  : in  std_logic;           -- Register_Load (HDU advance/bubble)
        d     : in  id_ex1_t;
        q     : out id_ex1_t
    );
end entity id_ex1_register;

architecture rtl of id_ex1_register is
    signal r : id_ex1_t := ID_EX1_BUBBLE;
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                r.valid <= '0';
                r.ctrl.reg_write <= '0';  -- preserve the reset contract
            elsif flush = '1' then
                r.valid <= '0';
            elsif load = '1' then
                r <= d;                  -- d.valid = '0' inserts a bubble
            end if;
        end if;
    end process;
    q <= r;
end architecture rtl;