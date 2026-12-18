library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

-- 8 x 32 register file, two combinational read ports, one clocked write
-- port, independent WB->ID bypass on each read port.  R0 is an ordinary
-- register (no Rd != 0 rule).  Reset clears all registers (team convention);
-- reset wins over a concurrent write.
entity register_file is
    generic (g_wb_bypass : boolean := true);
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
    signal bank_a, bank_b : reg_array_t;
    signal valid : std_logic_vector(7 downto 0) := (others => '0');
    -- WB bypass below supplies both ports on collisions. Never rely on
    -- the MLAB output during a simultaneous read and write to one address.
    attribute ramstyle : string;
    attribute ramstyle of bank_a, bank_b : signal is "MLAB, no_rw_check";
begin
    -- Two independent reads share one write. Reset invalidates stale data.
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                valid <= (others => '0');
            elsif we = '1' then
                valid(to_integer(unsigned(waddr))) <= '1';
                bank_a(to_integer(unsigned(waddr))) <= wdata;
                bank_b(to_integer(unsigned(waddr))) <= wdata;
            end if;
        end if;
    end process;

    rdata_a <= wdata when g_wb_bypass and we = '1' and waddr = raddr_a else
               -- synthesis translate_off
               (others => 'X') when is_x(raddr_a) else
               -- synthesis translate_on
               bank_a(to_integer(unsigned(raddr_a))) when valid(to_integer(unsigned(raddr_a))) = '1'
               else (others => '0');

    rdata_b <= wdata when g_wb_bypass and we = '1' and waddr = raddr_b else
               -- synthesis translate_off
               (others => 'X') when is_x(raddr_b) else
               -- synthesis translate_on
               bank_b(to_integer(unsigned(raddr_b))) when valid(to_integer(unsigned(raddr_b))) = '1'
               else (others => '0');

    -- synthesis translate_off
    -- The FPGA wrapper leaves this simulation-only view disconnected.
    debug : for i in valid'range generate
        regs(i) <= bank_a(i) when valid(i) = '1' else (others => '0');
    end generate;
    -- synthesis translate_on
end architecture rtl;
