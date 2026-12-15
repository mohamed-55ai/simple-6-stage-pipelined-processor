library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

entity tb_processor is end;
architecture test of tb_processor is
  signal clk, reset, intr, halted, store_commit, out_commit : std_logic := '0';
  signal in_port : word_t := x"00000029";
  signal out_port, pc, sp : word_t;
  signal flags : ccr_t;
  signal regs : reg_array_t;
begin
  dut : entity work.processor_core generic map (SIM_HEX => "programs/integration.hex")
    port map (clk, reset, intr, in_port, out_port, regs, pc, sp, flags,
              halted, store_commit, out_commit);
  process
    variable writes, outputs, irq_count : natural;
    variable frozen_pc : word_t;
    procedure tick is
    begin
      wait for 5 ns;
      clk <= '1';
      wait for 5 ns;
      clk <= '0';
    end procedure;
  begin
    -- Baseline, then shift the external interrupt across fetch, stalls and recoveries.
    for injection in 0 to 50 loop
      reset <= '1';
      intr <= '0';
      tick;
      tick;
      reset <= '0';
      writes := 0;
      outputs := 0;
      if injection = 0 then irq_count := 0; else irq_count := 1; end if;
      for cycle in 1 to 200 loop
        if cycle = injection then intr <= '1'; else intr <= '0'; end if;
        if store_commit = '1' then writes := writes + 1; end if;
        if out_commit = '1' then
          tick;
          outputs := outputs + 1;
          assert (outputs = 1 and out_port = x"0000004D") or
                 (outputs = 2 and out_port = x"0000002A")
            report "Unexpected OUT " & to_hstring(out_port) & " injection " & integer'image(injection) severity failure;
        else
          tick;
        end if;
        exit when halted = '1';
      end loop;
      assert halted = '1' report "Timeout at PC " & to_hstring(pc) &
        " injection " & integer'image(injection) severity failure;
      assert regs = reg_array_t'(x"00000003", x"0000004D", x"00000064", x"0000009A",
        x"0000009A", x"0000004D", x"0000002A", std_logic_vector(to_unsigned(irq_count, 32)))
        report "Register mismatch at IRQ cycle " & integer'image(injection) &
        " R0=" & to_hstring(regs(0)) & " R3=" & to_hstring(regs(3)) &
        " R4=" & to_hstring(regs(4)) & " R5=" & to_hstring(regs(5)) &
        " R7=" & to_hstring(regs(7)) severity failure;
      assert sp = x"00000FFF" and flags = "0000" and writes = 5 + irq_count and outputs = 2
        report "Stack, flags or commit count mismatch at IRQ cycle " & integer'image(injection) severity failure;
      frozen_pc := pc;
      for i in 1 to 4 loop
        tick;
        assert halted = '1' and pc = frozen_pc and store_commit = '0' and out_commit = '0'
          report "Side effect after HLT" severity failure;
      end loop;
    end loop;
    report "PASS tb_processor: baseline plus 50 IRQ timings" severity note;
    wait;
  end process;
end architecture;
