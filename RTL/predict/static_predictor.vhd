library ieee;
use ieee.std_logic_1164.all;

-- V8 opcode values from the current shared control-table proposal.
-- Interface is candidate-based; caller stores metadata only with packet_fire.
entity static_predictor is
  port (
    candidate_complete : in  std_logic;
    opcode             : in  std_logic_vector(4 downto 0);
    seq_pc             : in  std_logic_vector(11 downto 0);
    target_pc          : in  std_logic_vector(11 downto 0);
    pred_valid         : out std_logic;
    pred_taken         : out std_logic;
    pred_pc            : out std_logic_vector(11 downto 0)
  );
end entity static_predictor;

architecture rtl of static_predictor is
begin
  process (candidate_complete, opcode, seq_pc, target_pc)
  begin
    pred_valid <= '0';
    pred_taken <= '0';
    pred_pc <= seq_pc;
    if candidate_complete = '1' then
      case opcode is
        when "10101" | "10110" | "10111" => -- JZ/JN/JC: not taken
          pred_valid <= '1';
        when "11000" | "11001" =>             -- JMP/CALL: known W2 target
          pred_valid <= '1';
          pred_taken <= '1';
          pred_pc <= target_pc;
        when others => null;                   -- RET/RTI/INT not predicted
      end case;
    end if;
  end process;
end architecture rtl;
