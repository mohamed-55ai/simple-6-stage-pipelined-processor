library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;
entity tb_register_file is end;
architecture test of tb_register_file is
    signal clk, rst, we : std_logic := '0';
    signal a,b,w : reg_id_t := "000";
    signal late_a, late_b, x,y,z : word_t := (others=>'0');
    signal regs : reg_array_t;
    function rid(i:natural) return reg_id_t is
    begin return std_logic_vector(to_unsigned(i,3)); end;
begin
    dut: entity work.register_file port map (clk,rst,a,b,x,y,we,w,z,regs);
    late_rf: entity work.register_file generic map (g_wb_bypass => false)
        port map (clk,rst,a,b,late_a,late_b,we,w,z,open);
    process
        variable ref : reg_array_t := (others=>(others=>'0'));
        variable n : natural := 0;
        variable seed : unsigned(31 downto 0) := x"A5B64329";
    begin
        -- Allow device models to finish initialization, then issue a real reset.
        wait for 200 ns;
        rst <= '1';
        wait for 10 ns;
        clk <= '1';
        wait for 10 ns;
        clk <= '0';
        -- Read-only, writes, reset with write asserted, then refill.
        for mode in 0 to 3 loop
            for k in 0 to 7 loop
                for i in 0 to 7 loop
                    for j in 0 to 7 loop
                        n := n+1;
                        a<=rid(i); b<=rid(j); w<=rid(k);
                        seed := seed xor shift_left(seed, 13);
                        seed := seed xor shift_right(seed, 17);
                        seed := seed xor shift_left(seed, 5);
                        z <= std_logic_vector(seed);
                        if mode=2 then rst<='1'; else rst<='0'; end if;
                        if mode=0 then we<='0'; else we<='1'; end if;
                        wait for 10 ns;
                        assert late_a=ref(i) and late_b=ref(j)
                            report "Late RF bypassed before the write edge" severity failure;
                        if we='1' then ref(k):=z; end if;
                        assert x=ref(i) and y=ref(j) report "bypass" severity failure;
                        clk<='1';
                        if rst='1' then ref:=(others=>(others=>'0')); end if;
                        wait for 5 ns;
                        clk <= '0';
                        -- Keep WE asserted through consecutive writes during refill.
                        if mode /= 3 then we <= '0'; end if;
                        wait for 5 ns;
                        assert x=ref(i) and y=ref(j) and late_a=ref(i) and late_b=ref(j) and regs=ref report "stored" severity failure;
                    end loop;
                end loop;
            end loop;
        end loop;
        -- Read back each word from both banks with bypass disabled.
        we <= '0';
        for i in 0 to 7 loop
            a <= rid(i); b <= rid(i);
            wait for 10 ns;
            assert x=ref(i) and y=ref(i) report "refill mismatch" severity failure;
        end loop;
        report "PASS late RF 2048";
        report "PASS tb_register_file " & integer'image(n);
        wait;
    end process;
end;
