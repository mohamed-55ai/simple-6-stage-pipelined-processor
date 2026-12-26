library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity tb_irq_pc is end;
architecture test of tb_irq_pc is
  signal clk, reset, intr, sw, boot, fire, recover, empty : std_logic := '0';
  signal write_ok, read_ok, reply : std_logic := '0';
  signal pending, drain, push, read_req, load_pc, consume, commit : std_logic;
  signal resume_pc, frame_pc, vector_pc : addr_t;
  signal reply_data : word_t := (others => '0');
  signal recovery_pc : addr_t := x"345";
  signal flags : ccr_t;
begin
  dut : entity work.interrupt_controller port map (
    clk => clk, reset => reset, older_kill => '0', sw_int_valid => sw,
    sw_int_seq_pc => x"456", sw_int_idx => '1', current_ccr => "0101",
    intr => intr, final_halted => '0', stages_empty => empty, fetch_idle => '1',
    partial_header => '0', w1_outstanding => '0', boot_pc_load => boot, boot_pc => x"123",
    packet_fire => fire, candidate_seq_pc => x"222", candidate_pred_taken => '1',
    candidate_pred_pc => x"777", older_recovery_valid => recover, older_recovery_pc => recovery_pc,
    int_write_accepted => write_ok, int_read_accepted => read_ok,
    int_resp_valid => reply, int_resp_data => reply_data, int_busy => open,
    int_active => open, irq_drain => drain, irq_allow_w2 => open,
    int_write_req => push, int_read_req => read_req, int_sp_we => open,
    int_sp_addr_sel => open, int_sp_update_sel => open, int_sp_commit => commit,
    int_vector_select => open, int_idx_saved => open, saved_return_pc => frame_pc,
    saved_ccr => flags, int_load_pc => load_pc, int_load_pc_value => vector_pc,
    sw_int_consume => consume, drain_resume_pc => resume_pc, irq_pending => pending);

  process
    procedure tick is
    begin
      wait for 5 ns; clk <= '1'; wait for 5 ns; clk <= '0';
    end procedure;
    procedure service(expected_pc, target : addr_t; software : std_logic) is
    begin
      for i in 1 to 3 loop
        assert push = '1' and commit = '0' and frame_pc = expected_pc and flags = "0101"
          report "Frame changed while write was denied" severity failure;
        tick;
      end loop;
      write_ok <= '1'; wait for 1 ns;
      assert commit = '1' severity failure;
      tick; write_ok <= '0';
      for i in 1 to 2 loop
        assert read_req = '1' and push = '0' and commit = '0' severity failure;
        tick;
      end loop;
      read_ok <= '1'; tick; read_ok <= '0';
      tick; tick;
      assert read_req = '0' and load_pc = '0' severity failure;
      reply_data <= x"00000" & target; reply <= '1'; tick; reply <= '0';
      assert load_pc = '1' and vector_pc = target and consume = software
        report "Wrong vector or INT consume" severity failure;
      recovery_pc <= target; recover <= '1'; tick; recover <= '0';
      assert load_pc = '0' and consume = '0' severity failure;
    end procedure;
  begin
    reset <= '1'; tick; reset <= '0'; boot <= '1'; tick; boot <= '0';
    intr <= '1'; tick; intr <= '0'; tick; tick; tick;
    assert drain = '1' and resume_pc = x"123" severity failure;
    fire <= '1'; tick; fire <= '0';
    assert resume_pc = x"777" severity failure;
    recover <= '1'; tick; recover <= '0';
    assert resume_pc = x"345" report "Lost recovery during drain" severity failure;
    empty <= '1'; tick;
    service(x"345", x"ABC", '0');

    -- A new IRQ arrives while software INT is waiting to write its frame.
    empty <= '0'; sw <= '1'; intr <= '1'; tick; sw <= '0';
    service(x"456", x"678", '1');
    intr <= '0';
    assert pending = '1' and drain = '1' severity failure;
    tick;
    assert resume_pc = x"678" severity failure;
    empty <= '1'; tick;
    service(x"678", x"FED", '0');
    assert pending = '0' severity failure;
    report "PASS tb_irq_pc" severity note;
    wait;
  end process;
end architecture;
