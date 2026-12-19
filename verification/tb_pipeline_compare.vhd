library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library reference;
use work.isa_pkg.all;

-- Compare observable processor state every cycle, including holds and restarts.
entity tb_pipeline_compare is end;
architecture test of tb_pipeline_compare is
  signal clk, rst, intr : std_logic := '0';
  signal stimulus : word_t := x"89ABCDEF";
  signal a_regs : reference.isa_pkg.reg_array_t;
  signal b_regs : reg_array_t;
  signal a_out, b_out, a_pc, b_pc, a_sp, b_sp : word_t;
  signal a_flags, b_flags : ccr_t;
  signal a_events, b_events : std_logic_vector(2 downto 0);
begin
  original : entity reference.processor_core generic map (SIM_HEX => "stress.hex")
    port map (clk, rst, intr, stimulus, a_out, a_regs, a_pc, a_sp, a_flags,
              a_events(2), a_events(1), a_events(0));
  candidate : entity work.processor_core generic map (SIM_HEX => "stress.hex")
    port map (clk, rst, intr, stimulus, b_out, b_regs, b_pc, b_sp, b_flags,
              b_events(2), b_events(1), b_events(0));

  process
    variable checks : natural := 0;
    procedure tick is
    begin
      wait for 10 ns;
      clk <= '1';
      wait for 10 ns;
      clk <= '0';
      checks := checks + 1;
      assert a_out = b_out and a_pc = b_pc and a_sp = b_sp and
             a_flags = b_flags and a_events = b_events
        report "Pipeline state mismatch at tick " & integer'image(checks) severity failure;
      for i in b_regs'range loop
        assert a_regs(i) = b_regs(i)
          report "Register mismatch R" & integer'image(i) & " at tick " & integer'image(checks)
          severity failure;
      end loop;
      stimulus <= std_logic_vector(unsigned(stimulus) + x"19B34567");
    end procedure;
  begin
    for trial in 0 to 160 loop
      rst <= '1'; intr <= '0'; tick; tick;
      rst <= '0';
      if trial > 80 then
        for j in 1 to trial-80 loop tick; end loop;
        rst <= '1'; tick; rst <= '0';
      end if;
      for j in 1 to 300 loop
        if trial <= 80 and j = trial then intr <= '1'; else intr <= '0'; end if;
        tick;
        exit when a_events(2) = '1';
      end loop;
      assert a_events(2) = '1' and b_out = x"0000000E"
        report "Stress program timeout or wrong load result" severity failure;
    end loop;
    report "PASS pipeline comparison 161 runs, ticks=" & integer'image(checks);
    wait;
  end process;
end;
