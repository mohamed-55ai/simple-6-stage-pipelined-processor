library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity memory_controller is
  generic (g_check_conflict : boolean := true);
  port (
    clk, reset, run_enable, boot_req : in std_logic;
    boot_accepted, bootresp_valid : out std_logic;
    fetch_req, recovery_kill : in std_logic;
    fetch_address : in addr_t;
    fetch_accepted, fetchresp_valid : out std_logic;
    int_active, data_read_req, data_write_req : in std_logic;
    data_address : in addr_t;
    data_writedata : in word_t;
    data_read_accepted, data_write_accepted, int_read_accepted, int_write_accepted : out std_logic;
    dataresp_valid, intresp_valid : out std_logic;
    ram_en, ram_we : out std_logic;
    ram_address : out addr_t;
    ram_writedata : out word_t;
    ram_readdata : in word_t;
    resp_address : out addr_t;
    resp_data : out word_t
  );
end entity;

architecture rtl of memory_controller is
  type memory_owner_t is (FETCH, DATA, BOOT, INT);
  signal owner, tag : memory_owner_t;
  signal rd, wr, valid : std_logic;
  signal addr : addr_t;
begin
  arbitrate : process(reset, run_enable, boot_req, data_read_req, data_write_req,
                      int_active, data_address, recovery_kill, fetch_address, fetch_req)
  begin
    rd <= '0';
    wr <= '0';
    addr <= (others => '0');
    owner <= BOOT;
    if reset = '0' then
      if run_enable = '0' then
        rd <= boot_req;
      elsif g_check_conflict and data_read_req = '1' and data_write_req = '1' then
        null; -- reject the conflicting pair
      elsif int_active = '1' or data_read_req = '1' or data_write_req = '1' then
        if int_active = '1' then owner <= INT; else owner <= DATA; end if;
        addr <= data_address;
        rd <= data_read_req;
        wr <= data_write_req;
      elsif recovery_kill = '0' then
        owner <= FETCH;
        addr <= fetch_address;
        rd <= fetch_req;
      end if;
    end if;
  end process;

  ram_en <= rd or wr;
  ram_we <= wr;
  ram_address <= addr;
  ram_writedata <= data_writedata;
  boot_accepted <= rd when owner = BOOT else '0';
  fetch_accepted <= rd when owner = FETCH else '0';
  data_read_accepted <= rd when owner = DATA else '0';
  data_write_accepted <= wr when owner = DATA else '0';
  int_read_accepted <= rd when owner = INT else '0';
  int_write_accepted <= wr when owner = INT else '0';

  -- Tag advances alongside the RAM output, regardless of pipeline readiness.
  track : process(clk)
  begin
    if rising_edge(clk) then
      valid <= rd;
      if rd = '1' then
        tag <= owner;
        resp_address <= addr;
      end if;
      -- synthesis translate_off
      assert not (reset = '0' and run_enable = '1' and data_read_req = '1' and data_write_req = '1')
        report "Conflicting memory requests" severity error;
      -- synthesis translate_on
    end if;
  end process;

  resp_data <= ram_readdata;
  bootresp_valid <= valid and not reset when tag = BOOT else '0';
  fetchresp_valid <= valid and not reset and not recovery_kill when tag = FETCH else '0';
  dataresp_valid <= valid and not reset when tag = DATA else '0';
  intresp_valid <= valid and not reset when tag = INT else '0';
end architecture;
