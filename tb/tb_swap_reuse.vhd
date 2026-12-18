library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity tb_swap_reuse is end;
architecture test of tb_swap_reuse is
  signal clk, reset, intr, halted, store_commit, out_commit : std_logic := '0';
  signal out_port, pc, sp : word_t;
  signal flags : ccr_t;
  signal regs : reg_array_t;
  constant zero : word_t := (others => '0');
begin
  dut : entity work.processor_core generic map (SIM_HEX => "programs/swap_reuse.hex")
    port map (clk, reset, intr, zero, out_port, regs, pc, sp, flags,
              halted, store_commit, out_commit);
  process
    procedure tick is
    begin
      wait for 5 ns;
      clk <= '1';
      wait for 5 ns;
      clk <= '0';
    end procedure;
    variable expected_irq : word_t;
    variable outputs : natural;
  begin
    -- Sweep IRQ arrival and reset across dependent swaps, a load-use hazard and a taken branch.
    for scenario in 0 to 111 loop
      reset <= '1'; intr <= '0'; tick; tick;
      reset <= '0';
      if scenario >= 46 then
        for warmup in 1 to scenario - 45 loop tick; end loop;
        reset <= '1'; tick;
        assert halted = '0' and sp = x"00000FFF" and regs = reg_array_t'(others => zero)
          report "SWAP reset state mismatch" severity failure;
        reset <= '0';
      end if;
      expected_irq := zero;
      if scenario >= 1 and scenario <= 45 then expected_irq := x"00000001"; end if;
      outputs := 0;
      for cycle in 1 to 250 loop
        if scenario >= 1 and scenario <= 45 and cycle = scenario then intr <= '1';
        else intr <= '0'; end if;
        if out_commit = '1' then
          tick;
          outputs := outputs + 1;
          assert (outputs = 1 and out_port = x"FEDCBA98") or
                 (outputs = 2 and out_port = x"80000001")
            report "SWAP output mismatch in scenario " & integer'image(scenario) severity failure;
        else tick; end if;
        exit when halted = '1';
      end loop;
      assert halted = '1' and outputs = 2 and sp = x"00000FFF" and
        regs = reg_array_t'(x"00000000", x"80000001", x"FEDCBA98", x"80000001",
                             x"80000001", x"FEDCBA98", x"00000100", expected_irq)
        report "SWAP final state mismatch in scenario " & integer'image(scenario) &
          " R1=" & to_hstring(regs(1)) & " R2=" & to_hstring(regs(2)) &
          " R3=" & to_hstring(regs(3)) & " R7=" & to_hstring(regs(7)) severity failure;
    end loop;
    report "PASS tb_swap_reuse 112 scenarios" severity note;
    wait;
  end process;
end architecture;
