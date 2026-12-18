library ieee;
use ieee.std_logic_1164.all;

entity swap_temp is
  port (
    clk          : in  std_logic;
    rst          : in  std_logic;
    capture      : in  std_logic; -- live phase-0 EX1 fire
    phase1_use   : in  std_logic;
    phase1_fire  : in  std_logic;
    kill         : in  std_logic;
    original_a   : in  std_logic_vector(31 downto 0);
    temp_value   : out std_logic_vector(31 downto 0);
    temp_valid   : out std_logic
  );
end entity swap_temp;

architecture rtl of swap_temp is
  signal temp_q : std_logic_vector(31 downto 0) := (others => '0');
  signal valid_q : std_logic := '0';
begin
  temp_value <= temp_q;
  temp_valid <= valid_q;
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or kill = '1' then
        valid_q <= '0';
      elsif capture = '1' then
        temp_q <= original_a;
        valid_q <= '1';
      elsif phase1_use = '1' and phase1_fire = '1' then
        valid_q <= '0';
      end if;
    end if;
  end process;
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;

-- Execution-1 datapath wrapper. Control/record definitions remain in M2's
-- package; this entity exposes the currently agreed scalar bus interface.
entity ex1_stage is
  port (
    clk            : in  std_logic;
    rst            : in  std_logic;
    is_swap        : in  std_logic;
    swap_phase     : in  std_logic;
    temp_capture   : in  std_logic; -- qualified phase-0 EX1 fire
    temp_phase1_fire : in std_logic;
    older_kill     : in  std_logic;
    src_a_id       : in  std_logic_vector(2 downto 0);
    src_b_id       : in  std_logic_vector(2 downto 0);
    use_a          : in  std_logic;
    use_b          : in  std_logic;
    rf_a           : in  std_logic_vector(31 downto 0);
    rf_b           : in  std_logic_vector(31 downto 0);
    ex1_valid      : in  std_logic;
    ex1_regwrite   : in  std_logic;
    ex1_rd         : in  std_logic_vector(2 downto 0);
    ex1_ready      : in  std_logic;
    ex1_data       : in  std_logic_vector(31 downto 0);
    ex2_valid      : in  std_logic;
    ex2_regwrite   : in  std_logic;
    ex2_rd         : in  std_logic_vector(2 downto 0);
    ex2_ready      : in  std_logic;
    ex2_data       : in  std_logic_vector(31 downto 0);
    wb_valid       : in  std_logic;
    wb_regwrite    : in  std_logic;
    wb_rd          : in  std_logic_vector(2 downto 0);
    wb_ready       : in  std_logic;
    wb_data        : in  std_logic_vector(31 downto 0);
    alu_op         : in  std_logic_vector(3 downto 0);
    alu_src2_imm   : in  std_logic;
    en_c           : in  std_logic;
    is_shift       : in  std_logic;
    w2             : in  std_logic_vector(31 downto 0);
    fwd_a          : out std_logic_vector(31 downto 0);
    fwd_b          : out std_logic_vector(31 downto 0);
    base           : out std_logic_vector(11 downto 0);
    store_data     : out std_logic_vector(31 downto 0);
    alu_result     : out std_logic_vector(31 downto 0);
    alu_flags      : out std_logic_vector(2 downto 0); -- C,N,Z
    en_c_eff       : out std_logic;
    operands_ready : out std_logic
  );
end entity ex1_stage;

architecture structural of ex1_stage is
  signal select_a_i, select_b_i : std_logic_vector(1 downto 0);
  signal ready_a_i, ready_b_i : std_logic;
  signal fwd_a_i, fwd_b_i : std_logic_vector(31 downto 0);
  signal phase1_use_i : std_logic;
  signal alu_b_sel : std_logic_vector(2 downto 0);
  signal alu_b_i : std_logic_vector(31 downto 0);
  signal alu_a_i : std_logic_vector(31 downto 0);
  signal temp_i : std_logic_vector(31 downto 0);
  signal temp_valid_i : std_logic;
  signal temp_capture_i : std_logic;
  signal alu_fn_i : std_logic_vector(3 downto 0);
  signal z_i, n_i, c_i : std_logic;
begin
  fwd : entity work.forwarding_unit
    port map (src_a_id, src_b_id, use_a, use_b, rf_a, rf_b,
      ex1_valid, ex1_regwrite, ex1_rd, ex1_ready, ex1_data,
      ex2_valid, ex2_regwrite, ex2_rd, ex2_ready, ex2_data,
      wb_valid, wb_regwrite, wb_rd, wb_ready, wb_data,
      fwd_a_i, fwd_b_i, select_a_i, select_b_i, ready_a_i, ready_b_i);

  decoder : entity work.alu_control port map (alu_op, alu_fn_i);
  fwd_a <= fwd_a_i;
  fwd_b <= fwd_b_i;
  temp_capture_i <= temp_capture and is_swap and (not swap_phase);
  phase1_use_i <= is_swap and swap_phase;
  temp_reg : entity work.swap_temp
    port map (clk, rst, temp_capture_i, phase1_use_i,
              temp_phase1_fire, older_kill, fwd_a_i, temp_i, temp_valid_i);
  -- SWAP phase 1 follows a fired phase-0 capture; invalid data is not committed.
  alu_a_i <= temp_i when is_swap = '1' and swap_phase = '1'
             else fwd_a_i;
  -- Select the ALU input directly. Store data still uses forwarded B.
  alu_b_sel <= alu_src2_imm & select_b_i;
  with alu_b_sel select alu_b_i <=
    rf_b     when "000",
    ex1_data when "001",
    ex2_data when "010",
    wb_data  when "011",
    w2       when others;
  arithmetic : entity work.alu port map (alu_a_i, alu_b_i, w2, alu_fn_i,
                                         alu_result, z_i, n_i, c_i);
  base <= fwd_a_i(11 downto 0);
  store_data <= fwd_b_i;
  alu_flags <= c_i & n_i & z_i;
  en_c_eff <= en_c when (is_shift = '0' or w2 /= x"00000000") else '0';
  operands_ready <= ready_a_i and ready_b_i and
    (not (is_swap and swap_phase) or temp_valid_i);
end architecture structural;
