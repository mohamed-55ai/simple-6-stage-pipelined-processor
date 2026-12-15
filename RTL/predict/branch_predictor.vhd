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


library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Optional conditional-branch direction table. Static behavior is preserved
-- when ENABLE_DYNAMIC=false; no table process is elaborated in that build.
entity dynamic_predictor is
  generic (
    ENABLE_DYNAMIC : boolean := false;
    BHT_ENTRIES    : positive := 16
  );
  port (
    clk                : in  std_logic;
    rst                : in  std_logic;
    candidate_complete : in  std_logic;
    opcode             : in  std_logic_vector(4 downto 0);
    instruction_pc     : in  std_logic_vector(11 downto 0);
    seq_pc             : in  std_logic_vector(11 downto 0);
    target_pc          : in  std_logic_vector(11 downto 0);
    update_enable      : in  std_logic;
    update_conditional : in  std_logic;
    update_pc          : in  std_logic_vector(11 downto 0);
    actual_taken       : in  std_logic;
    pred_valid         : out std_logic;
    pred_taken         : out std_logic;
    pred_pc            : out std_logic_vector(11 downto 0)
  );
end entity dynamic_predictor;

architecture rtl of dynamic_predictor is
  type counter_array_t is array (0 to BHT_ENTRIES-1) of unsigned(1 downto 0);
  function is_conditional(op : std_logic_vector(4 downto 0)) return boolean is
  begin
    return op = "10101" or op = "10110" or op = "10111";
  end function;
begin
  static_only : if not ENABLE_DYNAMIC generate
    pred_valid <= '1' when candidate_complete = '1' and
      (is_conditional(opcode) or opcode = "11000" or opcode = "11001") else '0';
    pred_taken <= '1' when candidate_complete = '1' and
      (opcode = "11000" or opcode = "11001") else '0';
    pred_pc <= target_pc when candidate_complete = '1' and
      (opcode = "11000" or opcode = "11001") else seq_pc;
  end generate;

  dynamic_mode : if ENABLE_DYNAMIC generate
    signal counters : counter_array_t := (others => "01");
    function index_of(pc : std_logic_vector(11 downto 0)) return natural is
    begin
      -- The 16-entry proposal uses PC[3:0]; modulo supports other sizes.
      return to_integer(unsigned(pc(3 downto 0))) mod BHT_ENTRIES;
    end function;
  begin
    process (clk)
      variable idx : natural;
    begin
      if rising_edge(clk) then
        if rst = '1' then
          counters <= (others => "01");
        elsif update_enable = '1' and update_conditional = '1' then
          idx := index_of(update_pc);
          if actual_taken = '1' then
            if counters(idx) /= "11" then counters(idx) <= counters(idx) + 1; end if;
          else
            if counters(idx) /= "00" then counters(idx) <= counters(idx) - 1; end if;
          end if;
        end if;
      end if;
    end process;

    process (candidate_complete, opcode, instruction_pc, seq_pc, target_pc, counters)
      variable idx : natural;
    begin
      pred_valid <= '0'; pred_taken <= '0'; pred_pc <= seq_pc;
      if candidate_complete = '1' then
        if is_conditional(opcode) then
          pred_valid <= '1';
          idx := index_of(instruction_pc);
          if counters(idx)(1) = '1' then
            pred_taken <= '1'; pred_pc <= target_pc;
          end if;
        elsif opcode = "11000" or opcode = "11001" then
          pred_valid <= '1'; pred_taken <= '1'; pred_pc <= target_pc;
        end if;
      end if;
    end process;
  end generate;
end architecture rtl;
