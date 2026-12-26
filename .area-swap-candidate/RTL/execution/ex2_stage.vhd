library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Word-addressed EA; addition wraps modulo 4096 and is not byte-scaled.
entity effective_address is
  port (
    base     : in  std_logic_vector(11 downto 0);
    offset   : in  std_logic_vector(11 downto 0);
    address  : out std_logic_vector(11 downto 0)
  );
end entity effective_address;

architecture rtl of effective_address is
begin
  address <= std_logic_vector(unsigned(base) + unsigned(offset));
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;

-- EX2 decision/proposal only. Global PC and age-based recovery are external.
-- Unconditional identity follows the shared package rule: Pred_Valid with
-- BR_NONE identifies JMP/CALL; CCR bit 3 is reserved and ignored.
entity branch_resolution is
  port (
    branch_type        : in  std_logic_vector(1 downto 0); -- 01 JZ,10 JN,11 JC
    target_pc           : in  std_logic_vector(11 downto 0);
    seq_pc              : in  std_logic_vector(11 downto 0);
    pred_pc             : in  std_logic_vector(11 downto 0);
    pred_valid          : in  std_logic;
    ccr                 : in  std_logic_vector(3 downto 0); -- bit 3 unused
    ex2_fire            : in  std_logic;
    older_kill          : in  std_logic;
    correct_next_pc     : out std_logic_vector(11 downto 0);
    actual_taken        : out std_logic;
    branch_resolved     : out std_logic;
    redirect_valid      : out std_logic;
    redirect_pc         : out std_logic_vector(11 downto 0)
  );
end entity branch_resolution;

architecture rtl of branch_resolution is
begin
  process (branch_type, target_pc, seq_pc, pred_pc,
           pred_valid, ccr, ex2_fire, older_kill)
    variable taken_v : std_logic;
    variable uncond_v : std_logic;
    variable is_branch_v : std_logic;
    variable next_v  : std_logic_vector(11 downto 0);
    variable followed_v : std_logic_vector(11 downto 0);
  begin
    taken_v := '0';
    -- Shared M2 invariant: Pred_Valid marks control transfers; BR_NONE with
    -- Pred_Valid set identifies unconditional JMP/CALL.
    if pred_valid = '1' and branch_type = "00" then uncond_v := '1';
    else uncond_v := '0'; end if;
    case branch_type is
      when "01" => taken_v := ccr(0); -- Z
      when "10" => taken_v := ccr(1); -- N
      when "11" => taken_v := ccr(2); -- C
      when others => null;
    end case;
    if uncond_v = '1' then taken_v := '1'; end if;
    if pred_valid = '1' or branch_type /= "00" then is_branch_v := '1';
    else is_branch_v := '0'; end if;
    if taken_v = '1' then next_v := target_pc; else next_v := seq_pc; end if;
    if pred_valid = '1' then followed_v := pred_pc; else followed_v := seq_pc; end if;
    correct_next_pc <= next_v;
    actual_taken <= taken_v;
    redirect_pc <= next_v;
    if ex2_fire = '1' and older_kill = '0' and
       is_branch_v = '1' then
      branch_resolved <= '1';
      if next_v /= followed_v then redirect_valid <= '1';
      else redirect_valid <= '0'; end if;
    else
      branch_resolved <= '0';
      redirect_valid <= '0';
    end if;
  end process;
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;

-- EX2 combinational outputs. State updates live in CCR and the shared register.
entity ex2_stage is
  port (
    base              : in  std_logic_vector(11 downto 0);
    offset            : in  std_logic_vector(11 downto 0);
    branch_type       : in  std_logic_vector(1 downto 0);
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
    port map (branch_type, target_pc, seq_pc, pred_pc,
      pred_valid, ccr_value, ex2_fire, older_kill, correct_next_pc,
      actual_taken, branch_resolved, redirect_valid, redirect_pc);
end architecture structural;
