library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity tb_swap_area is end;
architecture test of tb_swap_area is
  signal clk, reset, intr, load, flush, ready, halted : std_logic := '0';
  signal src, result, output_data, sp : word_t;
  signal regs : reg_array_t;
  signal d, q : id_ex1_t := ID_EX1_BUBBLE;
  constant zero : word_t := (others => '0');
begin
  boundary : entity work.id_ex1_register port map (clk, reset, flush, load, d, q);
  ex1 : entity work.ex1_stage port map (
    is_swap => q.is_swap, swap_phase => q.swap_phase,
    src_a_id => q.rsrc1, src_b_id => q.rsrc2, use_a => q.use_a, use_b => q.use_b,
    rf_a => src, rf_b => x"89ABCDEF",
    ex1_valid => q.swap_phase, ex1_regwrite => '1', ex1_rd => "001",
    ex1_ready => '1', ex1_data => x"89ABCDEF",
    ex2_valid => '0', ex2_regwrite => '0', ex2_rd => "000", ex2_ready => '0', ex2_data => zero,
    wb_valid => '0', wb_regwrite => '0', wb_rd => "000", wb_ready => '0', wb_data => zero,
    alu_op => q.alu_op, alu_src2_imm => '0', en_c => '0', is_shift => '0', w2 => zero,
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
    procedure start_swap(value : word_t) is
    begin
      src <= value; load <= '1'; d.valid <= '1'; d.is_swap <= '1';
      d.rsrc1 <= "001"; d.rsrc2 <= "010"; d.swap_phase <= '0';
      d.use_a <= '1'; d.use_b <= '1'; d.alu_op <= ALU_PASS_B;
      tick;
      assert q.valid = '1' and ready = '1' and result = x"89ABCDEF"
        report "SWAP phase 0" severity failure;
      d.swap_phase <= '1'; d.use_a <= '0'; d.use_b <= '0'; d.alu_op <= ALU_PASS_A;
    end procedure;
    variable expected_irq : word_t;
  begin
    reset <= '1'; src <= zero; tick;
    reset <= '0';
    start_swap(x"FEDCBA98");
    tick;
    load <= '0'; d <= ID_EX1_BUBBLE;
    for i in 1 to 3 loop
      tick;
      assert q.valid = '1' and q.swap_phase = '1' and ready = '1' and result = x"FEDCBA98"
        report "SWAP lost original F1 during hold" severity failure;
    end loop;
    load <= '1'; tick;
    assert q.valid = '0' report "SWAP survived bubble" severity failure;
    start_swap(x"ABCD1234");
    flush <= '1'; tick; flush <= '0';
    assert q.valid = '0' report "Flushed SWAP phase 1 valid" severity failure;
    start_swap(x"12345678"); tick;
    assert q.valid = '1' and ready = '1' and result = x"12345678"
      report "SWAP after flush used stale data" severity failure;
    d <= ID_EX1_BUBBLE;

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
