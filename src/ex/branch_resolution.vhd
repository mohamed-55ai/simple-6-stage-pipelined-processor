library ieee;
use ieee.std_logic_1164.all;

-- EX2 decision/proposal only. Global PC and age-based recovery are external.
-- Contract conflict to track: this interface takes explicit is_uncond because
-- the shared handoff's Pred_Valid identity invariant is still a proposal. If
-- M2 freezes Pred_Valid as branch identity in every prediction mode, it can
-- be derived as Pred_Valid='1' and Branch_Type="00" and this port can go.
entity branch_resolution is
  port (
    branch_type        : in  std_logic_vector(1 downto 0); -- 01 JZ,10 JN,11 JC
    is_uncond           : in  std_logic;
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
  process (branch_type, is_uncond, target_pc, seq_pc, pred_pc,
           pred_valid, ccr, ex2_fire, older_kill)
    variable taken_v : std_logic;
    variable next_v  : std_logic_vector(11 downto 0);
    variable followed_v : std_logic_vector(11 downto 0);
  begin
    taken_v := '0';
    case branch_type is
      when "01" => taken_v := ccr(0); -- Z
      when "10" => taken_v := ccr(1); -- N
      when "11" => taken_v := ccr(2); -- C
      when others => null;
    end case;
    if is_uncond = '1' then taken_v := '1'; end if;
    if taken_v = '1' then next_v := target_pc; else next_v := seq_pc; end if;
    if pred_valid = '1' then followed_v := pred_pc; else followed_v := seq_pc; end if;
    correct_next_pc <= next_v;
    actual_taken <= taken_v;
    redirect_pc <= next_v;
    if ex2_fire = '1' and older_kill = '0' and
       (branch_type /= "00" or is_uncond = '1') then
      branch_resolved <= '1';
      if next_v /= followed_v then redirect_valid <= '1';
      else redirect_valid <= '0'; end if;
    else
      branch_resolved <= '0';
      redirect_valid <= '0';
    end if;
  end process;
end architecture rtl;
