library ieee;
use ieee.std_logic_1164.all;

-- Master regression harness for the component benches.
-- Each child bench owns its own local DUT wiring, clock and assertions. This
-- runs them concurrently. tb_processor checks the integrated core separately.
entity tb_component_regression is
end entity tb_component_regression;

architecture regression of tb_component_regression is
begin
  alu_forward : entity work.tb_alu_forward(test);
  ex2_branch : entity work.tb_ex2_branch(test);
  predictor : entity work.tb_predictor(test);
  decode_rf : entity work.tb_decode_rf(sim);
  writeback_halt : entity work.tb_writeback_halt(sim);
  memory_io : entity work.tb_memory_io(test);
  in_path : entity work.tb_in_ex1_to_mem(test);

  regression_window : process
  begin
    -- The memory and I/O regression completes in about 1.3 us; 5 us gives
    -- every child ample time. Their result notes appear in the transcript.
    wait for 5 us;
    report "Regression window finished; check each child bench PASS/ALL CHECKS PASSED note above."
      severity note;
    wait;
  end process;
end architecture regression;
