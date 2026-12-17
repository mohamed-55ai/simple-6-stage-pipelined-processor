library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity tb_swap_area is end;
architecture test of tb_swap_area is
  signal clk, reset, intr, phase, fire, kill, ready, halted : std_logic := '0';
  signal src, result, output_data, sp : word_t;
  signal regs : reg_array_t;
  signal op : alu_op_t;
  constant zero : word_t := (others => '0');
begin
  op <= ALU_PASS_B when phase = '0' else ALU_PASS_A;
  ex1 : entity work.ex1_stage port map (
    clk => clk, rst => reset, is_swap => '1', swap_phase => phase,
    temp_capture => fire, temp_phase1_fire => fire, older_kill => kill,
    src_a_id => "001", src_b_id => "010", use_a => not phase, use_b => not phase,
    rf_a => src, rf_b => x"89ABCDEF",
    ex1_valid => '0', ex1_regwrite => '0', ex1_rd => "000", ex1_ready => '0', ex1_data => zero,
    ex2_valid => '0', ex2_regwrite => '0', ex2_rd => "000", ex2_ready => '0', ex2_data => zero,
    wb_valid => '0', wb_regwrite => '0', wb_rd => "000", wb_ready => '0', wb_data => zero,
    alu_op => op, alu_src2_imm => '0', en_c => '0', is_shift => '0', w2 => zero,
    fwd_a => open, fwd_b => open, base => open, store_data => open,
    alu_result => result, alu_flags => open, en_c_eff => open, operands_ready => ready);

  core : entity work.processor_core generic map (SIM_HEX => "programs/swap_area.hex")
    port map (clk, reset, intr, zero, output_data, regs, open, sp, open, halted, open, open);

  process
    procedure tick is
    begin
      wait for 5 ns;
      clk <= '1';
      wait for 5 ns;
      clk <= '0';
    end procedure;
    procedure capture(value : word_t) is
    begin
      phase <= '0'; src <= value; fire <= '1';
      tick;
      assert ready = '1' and result = x"89ABCDEF" report "SWAP phase 0" severity failure;
      phase <= '1'; src <= zero; fire <= '0';
      wait for 1 ns;
      assert ready = '1' and result = value report "SWAP temp capture" severity failure;
    end procedure;
    variable expected_irq : word_t;
  begin
    reset <= '1'; src <= zero; tick;
    reset <= '0';
    capture(x"FEDCBA98");
    for i in 1 to 3 loop
      tick;
      assert ready = '1' and result = x"FEDCBA98" report "SWAP lost temp during hold" severity failure;
    end loop;
    fire <= '1'; tick; fire <= '0';
    assert ready = '0' report "SWAP temp reused after commit" severity failure;

    capture(x"ABCD1234");
    kill <= '1'; tick; kill <= '0';
    assert ready = '0' report "SWAP temp survived flush" severity failure;
    capture(x"12345678");
    fire <= '1'; tick; fire <= '0';

    -- Two dependent swaps, then a self-swap. Sweep IRQ arrival across the sequence.
    for injection in 0 to 20 loop
      reset <= '1'; intr <= '0'; tick; tick;
      reset <= '0';
      expected_irq := zero;
      if injection > 0 then expected_irq := x"00000001"; end if;
      for cycle in 1 to 150 loop
        if cycle = injection then intr <= '1'; else intr <= '0'; end if;
        tick;
        exit when halted = '1';
      end loop;
      assert halted = '1' and regs(1) = x"00000016" and regs(2) = x"00000021"
        and regs(3) = x"0000000B" and output_data = x"0000000B"
        and regs(7) = expected_irq and sp = x"00000FFF"
        report "SWAP mismatch at IRQ cycle " & integer'image(injection) &
          " R7=" & to_hstring(regs(7)) severity failure;
    end loop;
    report "PASS tb_swap_area" severity note;
    wait;
  end process;
end architecture;
