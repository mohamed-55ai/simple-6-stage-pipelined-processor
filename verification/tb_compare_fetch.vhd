library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

-- verification/compare_fetch.py builds original_fetch from the baseline revision.
-- The reference drives both memory responses so any divergence is detected.
entity tb_compare_fetch is end;
architecture test of tb_compare_fetch is
  type outputs is record
    req, complete, fire, redirect, idle, partial : std_logic;
    w1, w2 : word_t;
    pc, seq_pc, next_pc : addr_t;
  end record;
  signal ref, dut : outputs;
  signal clk, rst, response, busy, consume, stop, recover, fence, taken : std_logic := '0';
  signal addr : addr_t := x"FFD";
  signal data : word_t := (others => '0');
begin
  old_fetch: entity work.original_fetch port map (
    clk, rst, '1', response, data, addr, busy, consume, stop, recover, recover, fence,
    x"A01", taken, taken, ref.req, ref.complete, ref.fire, ref.redirect, ref.idle,
    ref.partial, ref.w1, ref.w2, ref.pc, ref.seq_pc, ref.next_pc);
  new_fetch: entity work.fetch_unit port map (
    clk, rst, '1', response, data, addr, busy, consume, stop, recover, recover, fence,
    x"A01", taken, taken, dut.req, dut.complete, dut.fire, dut.redirect, dut.idle,
    dut.partial, dut.w1, dut.w2, dut.pc, dut.seq_pc, dut.next_pc);
  process
    variable x : unsigned(31 downto 0) := x"7890FEDC";
    variable pc : unsigned(11 downto 0) := x"FFD";
    variable sent, redirected : std_logic;
    variable packets : natural := 0;
  begin
    rst <= '1'; wait for 5 ns; clk <= '1'; wait for 5 ns; clk <= '0'; rst <= '0';
    for i in 1 to 20000 loop
      x := x xor shift_left(x,13);
      x := x xor shift_right(x,17);
      x := x xor shift_left(x,5);
      busy <= x(0); consume <= x(1) and x(2); stop <= x(3) and x(4) and x(5) and x(6);
      recover <= x(7) and x(8) and x(9) and x(10); fence <= x(11) and x(12);
      taken <= x(13) and x(14) and x(15);
      wait for 5 ns;
      assert dut.req = ref.req and dut.complete = ref.complete and dut.fire = ref.fire and
        dut.redirect = ref.redirect and dut.idle = ref.idle and dut.partial = ref.partial
        report "Fetch control mismatch at " & integer'image(i) severity failure;
      if ref.complete = '1' then
        assert ref = dut report "Packet mismatch at " & integer'image(i) severity failure;
      end if;
      if ref.fire = '1' then packets := packets + 1; end if;
      redirected := ref.redirect;
      sent := ref.req and (x(16) or x(17));
      clk <= '1'; wait for 5 ns; clk <= '0';
      response <= sent; addr <= std_logic_vector(pc); data <= std_logic_vector(x);
      if recover = '1' then pc := x(31 downto 20);
      elsif redirected = '1' then pc := x"A01";
      elsif sent = '1' then pc := pc + 1;
      end if;
    end loop;
    report "PASS fetch comparison, packets=" & integer'image(packets);
    wait;
  end process;
end;