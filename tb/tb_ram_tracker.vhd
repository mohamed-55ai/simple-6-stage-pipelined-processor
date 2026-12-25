library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity tb_ram_tracker is end;
architecture test of tb_ram_tracker is
  signal clk, reset, run_en, boot_req, f_req, kill, active, rd, wr : std_logic := '0';
  signal ba, bv, fa, fv, dra, dwa, ira, iwa, dv, iv, en, we : std_logic;
  signal f_addr, d_addr, addr, reply_addr : addr_t := x"000";
  signal wd, ram_in, ram_out, reply : word_t := x"00000000";
begin
  ram : entity work.unified_ram generic map (SIM_HEX => "programs/fetch_fixture.hex", INIT_MIF => "programs/fetch_fixture.mif")
    port map (clk, en, we, addr, ram_in, ram_out);
  control : entity work.memory_controller port map (
    clk, reset, run_en, boot_req, ba, bv, f_req, kill, f_addr, fa, fv,
    active, rd, wr, d_addr, wd, dra, dwa, ira, iwa, dv, iv,
    en, we, addr, ram_in, ram_out, reply_addr, reply);

  process
    procedure tick(accepts : std_logic_vector(5 downto 0);
                   responses : std_logic_vector(3 downto 0)) is
    begin
      wait for 4 ns;
      assert (ba & fa & dra & dwa & ira & iwa) = accepts report "Bad acceptance" severity failure;
      assert (bv & fv & dv & iv) = responses report "Bad owner or latency" severity failure;
      clk <= '1'; wait for 5 ns; clk <= '0'; wait for 1 ns;
    end;
  begin
    reset <= '1'; tick("000000","0000");
    reset <= '0'; boot_req <= '1'; tick("100000","0000");
    boot_req <= '0'; tick("000000","1000");
    assert reply = x"F8000100" and reply_addr = x"000" severity failure;
    run_en <= '1'; f_req <= '1'; f_addr <= x"100"; tick("010000","0000");
    assert reply = x"48000001" and reply_addr = x"100" severity failure;
    rd <= '1'; d_addr <= x"500"; tick("001000","0100");
    assert reply = x"12345678" and reply_addr = x"500" severity failure;
    kill <= '1'; rd <= '0'; wr <= '1'; wd <= x"DEADBEEF"; d_addr <= x"FFF";
    tick("000100","0010");
    assert reply = x"12345678" severity failure;
    wr <= '0'; rd <= '1'; tick("001000","0000");
    assert reply = x"DEADBEEF" and reply_addr = x"FFF" severity failure;
    active <= '1'; rd <= '0'; kill <= '0'; tick("000000","0010");
    wr <= '1'; d_addr <= x"FFE"; tick("000001","0000");
    wr <= '0'; rd <= '1'; d_addr <= x"001"; tick("000010","0000");
    assert reply = x"00000300" severity failure;
    active <= '0'; rd <= '0'; tick("010000","0001");
    kill <= '1'; tick("000000","0000");
    kill <= '0'; tick("010000","0000");
    reset <= '1'; wr <= '1'; wd <= x"00000000"; d_addr <= x"FFF";
    tick("000000","0000");
    reset <= '0'; f_req <= '0'; wr <= '0'; rd <= '1'; tick("001000","0000");
    rd <= '0'; tick("000000","0010");
    assert reply = x"DEADBEEF" report "Reset changed RAM" severity failure;
    report "PASS tb_ram_tracker" severity note;
    wait;
  end process;
end architecture;
