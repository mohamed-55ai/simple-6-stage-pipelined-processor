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

    wb_data <= mem_wb.ld_data when mem_wb.mem_to_reg = WB_SELECT_MEM
               else mem_wb.alu_result;
    wb_rd        <= mem_wb.rd;
    wb_commit    <= commit;
    rf_we        <= commit and mem_wb.reg_write;
    wb_fwd_valid <= mem_wb.valid and mem_wb.reg_write and (not reset) and (not kill_wb);

    ret_event <= commit and mem_wb.is_ret_rti;
    rti_event <= commit and mem_wb.is_rti;
    hlt_event <= commit and mem_wb.is_hlt;
    ret_pc    <= mem_wb.ld_data(ADDR_WIDTH-1 downto 0);
    rti_flags <= mem_wb.ld_data(ADDR_WIDTH+CCR_WIDTH-1 downto ADDR_WIDTH);
end architecture rtl;