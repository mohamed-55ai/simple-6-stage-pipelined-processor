library ieee;
use ieee.std_logic_1164.all;

entity tb_stack_control_area is
end entity;

architecture test of tb_stack_control_area is
  signal clk : std_logic := '0';
  signal finished : std_logic := '0';
  signal reset : std_logic := '0';
  signal int_active : std_logic := '0';
  signal valid_dai, sp_we_dai, addr_dai, commit_dai : std_logic := '0';
  signal update_dai : std_logic_vector(1 downto 0) := "00";
  signal int_push, sp_we_int, addr_int, commit_int : std_logic := '0';
  signal update_int : std_logic_vector(1 downto 0) := "10";
  signal sp_value : std_logic_vector(31 downto 0);
  signal sp_mem_addr : std_logic_vector(11 downto 0);
begin
  clk <= not clk after 5 ns when finished = '0' else '0';

  dut : entity work.stack_control(rtl)
    port map (
      CLK => clk, Reset => reset, INT_MEM_Active => int_active,
      EX2_MEM_Valid => valid_dai, SP_WE_DAI => sp_we_dai,
      SP_Addr_Sel_DAI => addr_dai, SP_Update_Sel_DAI => update_dai,
      SP_CommitDAI => commit_dai, INT_PUSH_FRAME => int_push,
      SP_WE_INT => sp_we_int, SP_Addr_Sel_INT => addr_int,
      SP_Update_Sel_INT => update_int, SP_CommitINT => commit_int,
      SP_Current => sp_value, SP_Mem_addr => sp_mem_addr
    );

  checks : process
    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
  begin
    reset <= '1';
    tick;
    assert sp_value = x"00000FFF" report "reset SP value" severity failure;
    reset <= '0';

    -- POP/RET/RTI pair SP+1 addressing with incrementing.
    valid_dai <= '1';
    sp_we_dai <= '1';
    addr_dai <= '1';
    update_dai <= "01";
    wait for 1 ns;
    assert sp_mem_addr = x"000" report "SP+1 address at 0xFFF" severity failure;
    commit_dai <= '1';
    tick;
    assert sp_value = x"00001000" report "increment across address page" severity failure;

    -- PUSH uses SP addressing and decrements once.
    addr_dai <= '0';
    update_dai <= "10";
    tick;
    assert sp_value = x"00000FFF" report "DAI decrement" severity failure;

    -- Interrupt frame writes use the same SP/decrement pairing.
    int_active <= '1';
    int_push <= '1';
    sp_we_int <= '1';
    addr_int <= '0';
    update_int <= "10";
    commit_int <= '1';
    tick;
    assert sp_value = x"00000FFE" report "interrupt decrement" severity failure;
    int_active <= '0';
    int_push <= '0';
    commit_int <= '0';

    -- Walk through zero to cover full-width decrement wraparound.
    for i in 1 to 4094 loop
      tick;
    end loop;
    assert sp_value = x"00000000" report "SP decrement to zero" severity failure;
    tick;
    assert sp_value = x"FFFFFFFF" report "SP decrement wraparound" severity failure;

    -- The selected plus-one address and update share the same step result.
    addr_dai <= '1';
    update_dai <= "01";
    commit_dai <= '0';
    wait for 1 ns;
    assert sp_mem_addr = x"000" report "SP+1 address wraparound" severity failure;
    commit_dai <= '1';
    tick;
    assert sp_value = x"00000000" report "SP increment wraparound" severity failure;
    wait for 1 ns;
    assert sp_mem_addr = x"001" report "SP+1 address after wraparound" severity failure;
    tick;
    assert sp_value = x"00000001" report "SP increment from zero" severity failure;

    reset <= '1';
    tick;
    assert sp_value = x"00000FFF" report "reset overrides active update" severity failure;
    report "PASS tb_stack_control_area" severity note;
    finished <= '1';
    wait;
  end process;
end architecture;
