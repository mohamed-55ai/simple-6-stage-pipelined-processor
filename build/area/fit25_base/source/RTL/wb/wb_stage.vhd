library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity writeback is
    port (
        mem_wb     : in  mem_wb_t;
        committed  : in  std_logic;
        reset      : in  std_logic;
        kill_wb    : in  std_logic;

        wb_data    : out word_t;
        wb_rd      : out reg_id_t;
        wb_commit  : out std_logic;
        rf_we      : out std_logic;
        wb_fwd_valid : out std_logic;   -- payload usable for forwarding
        ret_event  : out std_logic;     -- RET or RTI, one-shot
        ret_pc     : out addr_t;        -- LD_Data[11:0]
        rti_event  : out std_logic;     -- RTI only, same cycle as ret_event
        rti_flags  : out ccr_t;         -- LD_Data[15:12]
        hlt_event  : out std_logic
    );
end entity writeback;

architecture rtl of writeback is
    signal commit : std_logic;
begin
    commit <= mem_wb.valid and (not committed) and (not reset) and (not kill_wb);

    wb_data <= mem_wb.data;
    wb_rd        <= mem_wb.rd;
    wb_commit    <= commit;
    rf_we        <= commit and mem_wb.reg_write;
    wb_fwd_valid <= mem_wb.valid and mem_wb.reg_write and (not reset) and (not kill_wb);

    ret_event <= commit and mem_wb.is_ret_rti;
    rti_event <= commit and mem_wb.is_rti;
    hlt_event <= commit and mem_wb.is_hlt;
    ret_pc    <= mem_wb.data(ADDR_WIDTH-1 downto 0);
    rti_flags <= mem_wb.data(ADDR_WIDTH+CCR_WIDTH-1 downto ADDR_WIDTH);
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- WB wrapper: MEM/WB register + writeback logic.
entity wb_stage is
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        flush        : in  std_logic;
        load         : in  std_logic;       -- MEM/WB register load (HDU)
        kill_wb      : in  std_logic;
        mem_wb_in    : in  mem_wb_t;

        mem_wb_q     : out mem_wb_t;
        committed    : out std_logic;
        wb_data      : out word_t;
        wb_rd        : out reg_id_t;
        wb_commit    : out std_logic;
        rf_we        : out std_logic;
        wb_fwd_valid : out std_logic;
        ret_event    : out std_logic;
        ret_pc       : out addr_t;
        rti_event    : out std_logic;
        rti_flags    : out ccr_t;
        hlt_event    : out std_logic
    );
end entity wb_stage;

architecture rtl of wb_stage is
    signal q_s      : mem_wb_t;
    signal done_s   : std_logic;
    signal commit_s : std_logic;
begin
    u_reg : entity work.mem_wb_register
        port map (clk => clk, reset => reset, flush => flush, load => load,
                  d => mem_wb_in, commit_now => commit_s,
                  q => q_s, committed => done_s);

    u_wb : entity work.writeback
        port map (mem_wb => q_s, committed => done_s, reset => reset,
                  kill_wb => kill_wb, wb_data => wb_data, wb_rd => wb_rd,
                  wb_commit => commit_s, rf_we => rf_we,
                  wb_fwd_valid => wb_fwd_valid, ret_event => ret_event,
                  ret_pc => ret_pc, rti_event => rti_event,
                  rti_flags => rti_flags, hlt_event => hlt_event);

    wb_commit <= commit_s;
    mem_wb_q  <= q_s;
    committed <= done_s;
end architecture rtl;
