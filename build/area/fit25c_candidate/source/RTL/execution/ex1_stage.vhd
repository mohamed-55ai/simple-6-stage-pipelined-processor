library ieee;
use ieee.std_logic_1164.all;

-- Execution-1 datapath wrapper. Control/record definitions remain in M2's
-- package; this entity exposes the currently agreed scalar bus interface.
entity ex1_stage is
  port (
    is_swap        : in  std_logic;
    swap_phase     : in  std_logic;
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
  signal alu_b_sel : std_logic_vector(2 downto 0);
  signal alu_b_i : std_logic_vector(31 downto 0);
  signal alu_a_i : std_logic_vector(31 downto 0);
  signal alu_fn_i : std_logic_vector(3 downto 0);
  signal z_i, n_i, c_i : std_logic;
begin
  fwd : entity work.forwarding_unit
    port map (src_a_id, src_b_id, use_a, use_b, rf_a, rf_b,
      ex1_valid, ex1_regwrite, ex1_rd, ex1_ready, ex1_data,
      ex2_valid, ex2_regwrite, ex2_rd, ex2_ready, ex2_data,
      wb_valid, wb_regwrite, wb_rd, wb_ready, wb_data,
      fwd_a_i, fwd_b_i, select_a_i, select_b_i, ready_a_i, ready_b_i);

  -- The ALU itself maps unknown operation codes to the same zero/NOP result.
  alu_fn_i <= alu_op;
  fwd_a <= fwd_a_i;
  fwd_b <= fwd_b_i;
  -- Phase 1 uses no source A, so the forwarding unit selects read_data1,
  -- which holds the forwarded F1 value captured at the phase handoff.
  alu_a_i <= fwd_a_i;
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
  operands_ready <= ready_a_i and ready_b_i;
end architecture structural;
