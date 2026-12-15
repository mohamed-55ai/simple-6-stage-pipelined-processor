library ieee;
use ieee.std_logic_1164.all;

-- Four-bit architectural container; bit 3 is deliberately unused and zero.
-- Drawing conflict: DataPath3.drawio.xml labels its flag register 3 bits,
-- while the shared V8 contract declares ccr_t as 4 bits. This implementation
-- follows the contract and treats CCR(2:0) as {C,N,Z} by indexed ports below.
entity ccr is
  port (
    clk             : in  std_logic;
    rst             : in  std_logic;
    ex2_fire        : in  std_logic;
    older_kill      : in  std_logic;
    alu_flags       : in  std_logic_vector(2 downto 0); -- C,N,Z
    en_z            : in  std_logic;
    en_n            : in  std_logic;
    en_c            : in  std_logic;
    branch_type     : in  std_logic_vector(1 downto 0);
    actual_taken    : in  std_logic;
    rti_commit      : in  std_logic;
    rti_flags       : in  std_logic_vector(3 downto 0);
    flags           : out std_logic_vector(3 downto 0)
  );
end entity ccr;

architecture rtl of ccr is
  signal flags_q : std_logic_vector(3 downto 0) := (others => '0');
begin
  flags <= flags_q;
  process (clk)
    variable next_v : std_logic_vector(3 downto 0);
  begin
    if rising_edge(clk) then
      if rst = '1' then
        flags_q <= (others => '0');
      elsif rti_commit = '1' then
        next_v := rti_flags;
        next_v(3) := '0';
        flags_q <= next_v;
      elsif ex2_fire = '1' and older_kill = '0' then
        next_v := flags_q;
        -- CCR bit mapping follows the V8 control table: Z=bit0,N=bit1,C=bit2.
        if en_z = '1' then next_v(0) := alu_flags(0); end if;
        if en_n = '1' then next_v(1) := alu_flags(1); end if;
        if en_c = '1' then next_v(2) := alu_flags(2); end if;
        if actual_taken = '1' then
          case branch_type is
            when "01" => next_v(0) := '0';
            when "10" => next_v(1) := '0';
            when "11" => next_v(2) := '0';
            when others => null;
          end case;
        end if;
        next_v(3) := '0';
        flags_q <= next_v;
      end if;
    end if;
  end process;
end architecture rtl;
