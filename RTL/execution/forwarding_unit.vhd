library ieee;
use ieee.std_logic_1164.all;

-- Newest matching producer wins; a matching but unready producer blocks older
-- matches and asks the hazard unit to hold the consumer.
entity forwarding_unit is
  port (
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
    fwd_a          : out std_logic_vector(31 downto 0);
    fwd_b          : out std_logic_vector(31 downto 0);
    select_a       : out std_logic_vector(1 downto 0);
    select_b       : out std_logic_vector(1 downto 0);
    ready_a        : out std_logic;
    ready_b        : out std_logic
  );
end entity forwarding_unit;

architecture rtl of forwarding_unit is
begin
  process (src_a_id, src_b_id, use_a, use_b, rf_a, rf_b,
           ex1_valid, ex1_regwrite, ex1_rd, ex1_ready, ex1_data,
           ex2_valid, ex2_regwrite, ex2_rd, ex2_ready, ex2_data,
           wb_valid, wb_regwrite, wb_rd, wb_ready, wb_data)
    -- Both ports use the same priority rule. Readiness belongs to the
    -- selected producer and must never let an older value win.
    procedure forward_operand(
      src : std_logic_vector(2 downto 0);
      used : std_logic;
      rf : std_logic_vector(31 downto 0);
      signal data : out std_logic_vector(31 downto 0);
      signal sel : out std_logic_vector(1 downto 0);
      signal ready : out std_logic) is
      variable source : std_logic_vector(1 downto 0);
    begin
      source := "00";
      if used = '1' then
        if ex1_valid = '1' and ex1_regwrite = '1' and ex1_rd = src then
          source := "01";
        elsif ex2_valid = '1' and ex2_regwrite = '1' and ex2_rd = src then
          source := "10";
        elsif wb_valid = '1' and wb_regwrite = '1' and wb_rd = src then
          source := "11";
        end if;
      end if;
      sel <= source;
      case source is
        when "01" => data <= ex1_data; ready <= ex1_ready;
        when "10" => data <= ex2_data; ready <= ex2_ready;
        when "11" => data <= wb_data;  ready <= wb_ready;
        when others => data <= rf;     ready <= '1';
      end case;
    end procedure;
  begin
    forward_operand(src_a_id, use_a, rf_a, fwd_a, select_a, ready_a);
    forward_operand(src_b_id, use_b, rf_b, fwd_b, select_b, ready_b);
  end process;
end architecture rtl;
