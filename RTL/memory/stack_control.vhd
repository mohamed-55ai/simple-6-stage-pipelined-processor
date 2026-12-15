library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity stack_control is
    port (
        CLK               : in  std_logic;
        Reset             : in  std_logic;
        -- Owner selector from MEM INT FSM ('0' = Pipeline/DAI, '1' = INT FSM)
        INT_MEM_Active    : in  std_logic;
        -- Pipeline / DAI stack inputs (from EX2/MEM & Data Access Control)
        EX2_MEM_Valid     : in  std_logic;
        SP_WE_DAI         : in  std_logic;
        SP_Addr_Sel_DAI   : in  std_logic; -- '0' = SP, '1' = SP + 1
        SP_Update_Sel_DAI : in  std_logic_vector(1 downto 0); -- "00"=Hold, "01"=+1, "10"=-1
        SP_CommitDAI      : in  std_logic;
        -- Interrupt Controller stack inputs (from MEM INT FSM)
        INT_PUSH_FRAME    : in  std_logic;
        SP_WE_INT         : in  std_logic;
        SP_Addr_Sel_INT   : in  std_logic; -- '0' = SP
        SP_Update_Sel_INT : in  std_logic_vector(1 downto 0); -- "10" = -1
        SP_CommitINT      : in  std_logic;
        -- Outputs
        SP_Current        : out std_logic_vector(31 downto 0); -- Architectural 32-bit SP (debug/WB)
        SP_Mem_addr       : out std_logic_vector(11 downto 0)  -- 12-bit physical address to MEM Addr MUX
    );
end entity stack_control;

architecture rtl of stack_control is
    constant SP_RESET_VAL : unsigned(31 downto 0) := to_unsigned(4095, 32); -- 0x00000FFF

    signal sp_reg        : unsigned(31 downto 0) := SP_RESET_VAL;
    signal sp_plus_1     : unsigned(31 downto 0);
    signal sp_minus_1    : unsigned(31 downto 0);

    -- Owner MUX outputs
    signal sp_commit_sel : std_logic;
    signal sp_we_sel     : std_logic;
    signal sp_upd_sel    : std_logic_vector(1 downto 0);
    signal sp_addr_sel   : std_logic;

    -- Enable & Next-SP selection signals
    signal valid_owner   : std_logic;
    signal actual_sp_we  : std_logic;
    signal sp_en         : std_logic;
    signal mux_upd_ctrl  : std_logic_vector(1 downto 0);
    signal next_sp       : unsigned(31 downto 0);
begin
    -- 1. Arithmetic units (+1 and -1)
    sp_plus_1  <= sp_reg + 1;
    sp_minus_1 <= sp_reg - 1;

    -- 2. Owner priority MUXes controlled by INT_MEM_Active
    sp_commit_sel <= SP_CommitINT      when (INT_MEM_Active = '1') else SP_CommitDAI;
    sp_we_sel     <= SP_WE_INT         when (INT_MEM_Active = '1') else SP_WE_DAI;
    sp_upd_sel    <= SP_Update_Sel_INT when (INT_MEM_Active = '1') else SP_Update_Sel_DAI;
    sp_addr_sel   <= SP_Addr_Sel_INT   when (INT_MEM_Active = '1') else SP_Addr_Sel_DAI;

    -- 3. Validity OR gate & 3-input AND gate for Actual_SP_WE
    valid_owner  <= EX2_MEM_Valid or INT_PUSH_FRAME;
    actual_sp_we <= sp_commit_sel and sp_we_sel and valid_owner;

    -- 4. Reset override logic (forces selector "11" -> 4095 and enables SP register)
    sp_en        <= actual_sp_we or Reset;
    mux_upd_ctrl <= "11" when (Reset = '1') else sp_upd_sel;

    -- 5. 4-to-1 Next-SP MUX
    with mux_upd_ctrl select
        next_sp <= sp_reg       when "00",
                   sp_plus_1    when "01",
                   sp_minus_1   when "10",
                   SP_RESET_VAL when others; -- "11" (Reset = 4095)

    -- 6. 32-bit SP Register
    process (CLK)
    begin
        if rising_edge(CLK) then
            if sp_en = '1' then
                sp_reg <= next_sp;
            end if;
        end if;
    end process;

    -- 7. Output assignments (12-bit physical memory address & 32-bit debug SP)
    SP_Mem_addr <= std_logic_vector(sp_plus_1(11 downto 0)) when (sp_addr_sel = '1') else
                   std_logic_vector(sp_reg(11 downto 0));
    SP_Current  <= std_logic_vector(sp_reg);

end architecture rtl;