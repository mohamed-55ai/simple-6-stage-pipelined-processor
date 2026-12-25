library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

-- 8 x 32 register file, two combinational read ports, one clocked write
-- port, optional WB->ID bypass on each read port.  R0 is an ordinary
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
    -- Both asynchronous ports read the same resettable flip-flops.
    signal bank : reg_array_t := (others => (others => '0'));
    attribute ramstyle : string;
    attribute ramstyle of bank : signal is "logic";
    -- Each pair contributes at most one word. Keep four-input
    -- functions separate from the final OR on each read port.
    type pair_array_t is array (0 to 3) of word_t;
    signal part_a, part_b : pair_array_t;
    attribute keep : boolean;
    attribute keep of part_a, part_b : signal is true;

    function read_pair(words : reg_array_t; addr : reg_id_t; first : natural) return word_t is
        variable x, y : word_t := (others => '0');
    begin
        if addr = std_logic_vector(to_unsigned(first, addr'length)) then
            x := words(first);
        end if;
        if addr = std_logic_vector(to_unsigned(first+1, addr'length)) then
            y := words(first+1);
        end if;
        x := x or y;
        return x;
    end function;
begin
    pairs : for i in pair_array_t'range generate
        part_a(i) <= read_pair(bank, raddr_a, 2*i);
        part_b(i) <= read_pair(bank, raddr_b, 2*i);
    end generate;

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                bank <= (others => (others => '0'));
            elsif we = '1' then
                bank(to_integer(unsigned(waddr))) <= wdata;
            end if;
        end if;
    end process;

    rdata_a <= wdata when g_wb_bypass and we = '1' and waddr = raddr_a else
               -- synthesis translate_off
               (others => 'X') when is_x(raddr_a) else
               -- synthesis translate_on
               part_a(0) or part_a(1) or part_a(2) or part_a(3);
    rdata_b <= wdata when g_wb_bypass and we = '1' and waddr = raddr_b else
               -- synthesis translate_off
               (others => 'X') when is_x(raddr_b) else
               -- synthesis translate_on
               part_b(0) or part_b(1) or part_b(2) or part_b(3);
    regs <= bank;
end architecture rtl;
