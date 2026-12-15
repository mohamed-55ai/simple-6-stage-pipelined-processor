library ieee;
use ieee.std_logic_1164.all;

-- Master regression harness for all current self-checking member benches.
-- Each child bench owns its own local DUT wiring, clock and assertions. This
-- runs them concurrently; it is not a substitute for the missing processor top.
entity tb_member2_3_4_regression is
end entity tb_member2_3_4_regression;

architecture regression of tb_member2_3_4_regression is
begin
  m3_alu_forward : entity work.tb_alu_forward(test);
  m3_ex2_branch : entity work.tb_ex2_branch(test);
  m3_predictor : entity work.tb_predictor(test);
  m2_decode_rf : entity work.tb_decode_rf(sim);
  m2_writeback_halt : entity work.tb_writeback_halt(sim);
  m4_option_b : entity work.tb_member4_opt_b(test);
  m3_m4_in_path : entity work.tb_in_ex1_to_mem(test);

  regression_window : process
  begin
    -- M4's current directed regression completes in about 1.3 us; 5 us gives
    -- every child ample time. Their result notes appear in the transcript.
    wait for 5 us;
    report "Regression window finished; check each child bench PASS/ALL CHECKS PASSED note above."
      severity note;
    wait;
  end process;
end architecture regression;
