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
    variable da, db : std_logic_vector(31 downto 0);
    variable sa, sb : std_logic_vector(1 downto 0);
    variable ra, rb : std_logic;
  begin
    da := rf_a; db := rf_b; sa := "00"; sb := "00"; ra := '1'; rb := '1';
    if use_a = '1' then
      if ex1_valid = '1' and ex1_regwrite = '1' and ex1_rd = src_a_id then
        da := ex1_data; sa := "01"; ra := ex1_ready;
      elsif ex2_valid = '1' and ex2_regwrite = '1' and ex2_rd = src_a_id then
        da := ex2_data; sa := "10"; ra := ex2_ready;
      elsif wb_valid = '1' and wb_regwrite = '1' and wb_rd = src_a_id then
        da := wb_data; sa := "11"; ra := wb_ready;
      end if;
    end if;
    if use_b = '1' then
      if ex1_valid = '1' and ex1_regwrite = '1' and ex1_rd = src_b_id then
        db := ex1_data; sb := "01"; rb := ex1_ready;
      elsif ex2_valid = '1' and ex2_regwrite = '1' and ex2_rd = src_b_id then
        db := ex2_data; sb := "10"; rb := ex2_ready;
      elsif wb_valid = '1' and wb_regwrite = '1' and wb_rd = src_b_id then
        db := wb_data; sb := "11"; rb := wb_ready;
      end if;
    end if;
    fwd_a <= da; fwd_b <= db; select_a <= sa; select_b <= sb;
    ready_a <= ra; ready_b <= rb;
  end process;
end architecture rtl;
