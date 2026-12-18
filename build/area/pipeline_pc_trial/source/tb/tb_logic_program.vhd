library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity tb_logic_program is end;
architecture test of tb_logic_program is
  signal clk, reset, halted, wr, output_event : std_logic := '0';
  signal result : word_t;
  signal regs : reg_array_t;
  signal flags : ccr_t;
begin
  dut : entity work.processor_core generic map (SIM_HEX => "programs/logic.hex")
    port map (clk, reset, '0', x"00000000", result, regs, open, open, flags, halted, wr, output_event);
  process
    variable outputs : natural := 0;
  begin
    reset <= '1';
    for cycle in 1 to 120 loop
      wait for 5 ns;
      assert wr /= '1' report "Discarded store committed" severity failure;
      if output_event = '1' then outputs := outputs + 1; end if;
      clk <= '1';
      wait for 5 ns;
      clk <= '0';
      reset <= '0';
      exit when halted = '1';
    end loop;
    assert halted = '1' and outputs = 1 and result = x"FFFFFFFA" and flags = "0010"
      and regs(1) = x"00000005" and regs(2) = x"FFFFFFFA"
      and regs(3) = x"00000000" and regs(4) = result
      report "Logic, branch or shift mismatch" severity failure;
    report "PASS tb_logic_program" severity note;
    wait;
  end process;
end architecture;
