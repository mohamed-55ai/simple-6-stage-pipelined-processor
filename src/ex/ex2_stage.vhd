library ieee;
use ieee.std_logic_1164.all;

-- EX2 combinational outputs. State updates live in CCR and the shared register.
entity ex2_stage is
  port (
    base              : in  std_logic_vector(11 downto 0);
    offset            : in  std_logic_vector(11 downto 0);
    branch_type       : in  std_logic_vector(1 downto 0);
    is_uncond         : in  std_logic;
    target_pc         : in  std_logic_vector(11 downto 0);
    seq_pc            : in  std_logic_vector(11 downto 0);
    pred_pc           : in  std_logic_vector(11 downto 0);
    pred_valid        : in  std_logic;
    ccr_value         : in  std_logic_vector(3 downto 0);
    ex2_fire          : in  std_logic;
    older_kill        : in  std_logic;
    effective_address : out std_logic_vector(11 downto 0);
    actual_taken      : out std_logic;
    correct_next_pc   : out std_logic_vector(11 downto 0);
    branch_resolved   : out std_logic;
    redirect_valid    : out std_logic;
    redirect_pc       : out std_logic_vector(11 downto 0)
  );
end entity ex2_stage;

architecture structural of ex2_stage is
begin
  ea : entity work.effective_address port map (base, offset, effective_address);
  br : entity work.branch_resolution
    port map (branch_type, is_uncond, target_pc, seq_pc, pred_pc,
      pred_valid, ccr_value, ex2_fire, older_kill, correct_next_pc,
      actual_taken, branch_resolved, redirect_valid, redirect_pc);
end architecture structural;
