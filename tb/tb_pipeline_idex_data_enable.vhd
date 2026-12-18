library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity tb_pipeline_idex_data_enable is end entity;

architecture test of tb_pipeline_idex_data_enable is
  signal clk, reset, flush, load : std_logic := '0';
  signal d, q : id_ex1_t := ID_EX1_BUBBLE;
begin
  dut : entity work.id_ex1_register port map (clk, reset, flush, load, d, q);

  process
    procedure tick is
    begin
      wait for 5 ns;
      clk <= '1';
      wait for 5 ns;
      clk <= '0';
      wait for 1 ns;
    end procedure;
  begin
    -- A normal load establishes a valid instruction and nontrivial controls.
    d.pc <= x"123"; d.seq_pc <= x"456";
    d.read_data1 <= x"89ABCDEF"; d.read_data2 <= x"76543210";
    d.w2 <= x"FEDCBA98"; d.valid <= '1';
    d.ctrl.reg_write <= '1'; d.ctrl.is_mem_read <= '1';
    load <= '1';
    tick;
    assert q.valid = '1' and q.ctrl.reg_write = '1' and q.ctrl.is_mem_read = '1' and
           q.pc = x"123" and q.seq_pc = x"456" and
           q.read_data1 = x"89ABCDEF" and q.read_data2 = x"76543210" and
           q.w2 = x"FEDCBA98"
      report "Normal ID/EX1 load mismatch" severity failure;

    -- Flush wins for validity and controls, while the invalid payload may load.
    d.pc <= x"234"; d.seq_pc <= x"567";
    d.read_data1 <= x"01234567"; d.read_data2 <= x"89ABCDEF";
    d.w2 <= x"80000001"; d.ctrl.reg_write <= '0'; d.ctrl.is_mem_read <= '0';
    flush <= '1';
    tick;
    assert q.valid = '0' and q.ctrl.reg_write = '1' and q.ctrl.is_mem_read = '1' and
           q.pc = x"234" and q.seq_pc = x"567" and
           q.read_data1 = x"01234567" and q.read_data2 = x"89ABCDEF" and
           q.w2 = x"80000001"
      report "Flush/load priority or invalid-payload capture mismatch" severity failure;

    -- Reset still clears validity and the documented reg_write control.
    flush <= '0'; reset <= '1';
    d.pc <= x"345"; d.seq_pc <= x"678";
    d.read_data1 <= x"FFFFFFFF"; d.read_data2 <= x"00000001";
    d.w2 <= x"DEADBEEF"; d.ctrl.reg_write <= '1'; d.ctrl.is_mem_read <= '0';
    tick;
    assert q.valid = '0' and q.ctrl.reg_write = '0' and q.ctrl.is_mem_read = '1' and
           q.pc = x"345" and q.seq_pc = x"678" and
           q.read_data1 = x"FFFFFFFF" and q.read_data2 = x"00000001" and
           q.w2 = x"DEADBEEF"
      report "Reset/load priority or ID/EX1 reset contract mismatch" severity failure;

    -- With no load, data still holds during and after reset.
    load <= '0'; reset <= '0';
    d.read_data1 <= x"AAAAAAAA"; d.read_data2 <= x"55555555"; d.w2 <= x"11111111";
    tick;
    assert q.valid = '0' and q.read_data1 = x"FFFFFFFF" and
           q.read_data2 = x"00000001" and q.w2 = x"DEADBEEF"
      report "ID/EX1 payload did not hold without load" severity failure;

    reset <= '1';
    tick;
    assert q.valid = '0' and q.ctrl.reg_write = '0' and q.w2 = x"DEADBEEF"
      report "Reset without load changed retained payload" severity failure;

    -- A normal bubble load still replaces the record and keeps valid low.
    reset <= '0'; d <= ID_EX1_BUBBLE;
    d.read_data1 <= x"00000002"; d.read_data2 <= x"00000003"; d.w2 <= x"00000004";
    load <= '1';
    tick;
    assert q.valid = '0' and q.read_data1 = x"00000002" and
           q.read_data2 = x"00000003" and q.w2 = x"00000004" and
           q.ctrl.reg_write = '0'
      report "Bubble load mismatch" severity failure;

    report "PASS pipeline ID/EX1 data enable 6 cases" severity note;
    wait;
  end process;
end architecture test;