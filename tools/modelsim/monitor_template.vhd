-- make_sim.py fills the input table and optional interrupt schedule.
library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity extra_monitor is
  generic (img : string := "program.hex");
end entity;

architecture test of extra_monitor is
  signal irq, clk, rst, halted, stored, out_commit : std_logic := '0';
  signal din, dout, pc, sp : word_t;
  signal regs : reg_array_t;
  signal flags : ccr_t;
  type input_list is array (natural range <>) of word_t;
  -- One extra word keeps DIN defined after the final input is consumed.
  constant inputs : input_list := (@INPUTS@);
begin
  dut : entity work.processor_core
    generic map (SIM_HEX => img)
    port map (clk, rst, irq, din, dout, regs, pc, sp, flags, halted, stored, out_commit);

  stimulus : process
    variable n : natural := 0;
    variable emit : boolean;
    variable start : integer := -1;
    variable prev : reg_array_t := (others => (others => '0'));
    variable prev_flags : ccr_t := (others => '0');
  begin
    rst <= '1';
    din <= inputs(0);
    for i in 1 to 100000 loop
      wait for 5 ns;
      emit := out_commit = '1';
      if work.probe.consume_in = '1' then
        assert n < inputs'high report "Missing IN value" severity failure;
        n := n + 1;
      end if;
      clk <= '1';
      wait for 5 ns;
      clk <= '0';
      rst <= '0';
      din <= inputs(n);
      if emit and dout = x"00000070" and start = -1 then
        start := i;
      end if;
      irq <= '0';
      if start /= -1 and (@IRQ_CONDITION@) then
        irq <= '1';
        report "IRQ delay " & integer'image(i - start + 1);
      end if;
      if emit then
        report "OUTPUT " & to_hstring(dout);
      end if;
      for j in 0 to 7 loop
        if regs(j) /= prev(j) then
          report "REG " & integer'image(j) & " " & to_hstring(regs(j));
        end if;
      end loop;
      prev := regs;
      if prev_flags /= flags then
        report "CCR " & to_hstring(flags);
      end if;
      prev_flags := flags;
      if halted = '1' then
        report "DONE " & integer'image(i) & " IN " & integer'image(n)
          & " SP " & to_hstring(sp) & " F " & to_hstring(flags);
        exit;
      end if;
    end loop;
    assert halted = '1' report "TIMEOUT" severity failure;
    wait;
  end process;
end architecture;
