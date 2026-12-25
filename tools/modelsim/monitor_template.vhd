library ieee;use ieee.std_logic_1164.all;use work.isa_pkg.all;
entity extra_monitor is generic(img:string:="Branch.hex";idx:natural:=0);end;
architecture test of extra_monitor is
signal irq,clk,rst,h,w,o:std_logic:='0';
signal din,dout,pc,sp:word_t;
signal regs:reg_array_t;signal flags:ccr_t;
type vec is array (0 to 7) of word_t;
type tbl is array (0 to 4) of vec;
constant inputs:tbl:=(
(x"00000030",x"00000050",x"00000100",x"00000300",x"0000FFFF",x"0000FFFF",x"00000400",x"00000000"),
(others=>x"00000000"),
(x"0010FE19",x"0021FFFF",x"00E5F320",x"00000600",others=>x"00000000"),
(x"0000000E",x"00000010",others=>x"00000000"),
(x"00000009",x"00000030",others=>x"00000000"));
begin
dut:entity work.processor_core generic map(SIM_HEX=>img) port map(clk,rst,irq,din,dout,regs,pc,sp,flags,h,w,o);
process variable n:natural:=0;variable emit:boolean;variable start:integer:=-1000;
variable prev:reg_array_t:=(others=>(others=>'0'));variable pf:ccr_t:="0000";
begin
rst<='1';din<=inputs(idx)(0);
for i in 1 to 1000 loop
wait for 5 ns;emit:=o='1';
if work.probe.consume_in='1' then n:=n+1;end if;
clk<='1';wait for 5 ns;clk<='0';rst<='0';din<=inputs(idx)(n);
if emit and dout=x"00000070" then start:=i;end if;
irq<='0';
if (idx=2 and (i-start=19 or i-start=50 or i-start=82)) or (idx=3 and (i-start=31 or i-start=80 or i-start=130)) then
irq<='1';report "IRQ delay "&integer'image(i-start+1);end if;
if emit then report "OUTPUT "&to_hstring(dout);end if;
for j in 0 to 7 loop
if regs(j)/=prev(j) then report "REG "&integer'image(j)&" "&to_hstring(regs(j));end if;
end loop;prev:=regs;
if pf/=flags then report "CCR "&to_hstring(flags);end if;pf:=flags;
if h='1' then report "DONE "&integer'image(i)&" IN "&integer'image(n)&" SP "&to_hstring(sp)&" F "&to_hstring(flags);exit;end if;
end loop;
if h/='1' then report "TIMEOUT";end if;wait;end process;
end;
