library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

-- 8 x 32 register file, two combinational read ports, one clocked write
-- port, independent WB->ID bypass on each read port.  R0 is an ordinary
-- register (no Rd != 0 rule).  Reset clears all registers (team convention);
-- reset wins over a concurrent write.
entity register_file is
    port (
        clk     : in  std_logic;
        reset   : in  std_logic;
        raddr_a : in  reg_id_t;
        raddr_b : in  reg_id_t;
        rdata_a : out word_t;
        rdata_b : out word_t;
        we      : in  std_logic;       -- RF_WE = WB_Commit and RegWrite
        waddr   : in  reg_id_t;
        wdata   : in  word_t;          -- WB_Data
        regs    : out reg_array_t      -- debug visibility R0..R7
    );
end entity register_file;

architecture rtl of register_file is
    signal r : reg_array_t := (others => (others => '0'));
begin
    -- Each register has a one-hot write enable and shares the WB data bus.
    bank : for i in r'range generate
        process (clk)
        begin
            if rising_edge(clk) then
                if reset = '1' then
                    r(i) <= (others => '0');
                elsif we = '1' and waddr = std_logic_vector(to_unsigned(i, REG_ID_WIDTH)) then
                    r(i) <= wdata;
                end if;
            end if;
        end process;
    end generate;

    -- write-through bypass: a write at this edge is visible to ID now
    rdata_a <= wdata when (we = '1' and waddr = raddr_a)
               -- synthesis translate_off
               else (others => 'X') when is_x(raddr_a)
               -- synthesis translate_on
               else r(to_integer(unsigned(raddr_a)));
    rdata_b <= wdata when (we = '1' and waddr = raddr_b)
               -- synthesis translate_off
               else (others => 'X') when is_x(raddr_b)
               -- synthesis translate_on
               else r(to_integer(unsigned(raddr_b)));

    regs <= r;
end architecture rtl;