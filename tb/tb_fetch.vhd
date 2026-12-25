library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

entity tb_fetch is end;
architecture test of tb_fetch is
  signal clk, reset, recovery, fence, stall, data_req : std_logic := '0';
  signal boot_req, boot_ok, boot_v, running, req, accepted, fv : std_logic;
  signal en, we, consume, halt, complete, fire, redirect, idle, partial : std_logic;
  signal taken, pred_valid : std_logic;
  signal addr, ra, fa, pc, seq_pc, target, pred_pc, resume : addr_t;
  signal wd, ram_out, reply, req_pc, w1, w2 : word_t;
  signal candidate, q : if_id_t;
begin
  ram : entity work.unified_ram generic map (SIM_HEX => "programs/fetch_fixture.hex", INIT_MIF => "programs/fetch_fixture.mif")
    port map (clk, en, we, addr, wd, ram_out);
  control : entity work.memory_controller port map (
    clk, reset, running, boot_req, boot_ok, boot_v, req, recovery, fa, accepted, fv,
    '0', data_req, '0', x"500", x"00000000", open, open, open, open, open, open,
    en, we, addr, wd, ram_out, ra, reply);
  counter : entity work.pc_controller port map (
    clk, reset, boot_ok, boot_v, reply, accepted, recovery, target,
    redirect, pred_pc, req_pc, fa, boot_req, running);
  unit : entity work.fetch_unit port map (
    clk, reset, running, fv, reply, ra, q.valid, consume, halt,
    recovery, recovery, fence, pred_pc, taken, pred_valid, req, complete, fire,
    redirect, idle, partial, w1, w2, pc, seq_pc, resume);
  candidate <= (w1, w2, pc, seq_pc, taken, pred_valid, complete);
  boundary : entity work.if_id_register port map (clk, reset, recovery, fire, consume, candidate, q);

  -- Stand-ins for Decode readiness, live HLT detection and the static predictor.
  consume <= q.valid and not stall and not recovery;
  halt <= '1' when q.valid = '1' and q.w1(31 downto 27) = "00001" else '0';
  taken <= '1' when complete = '1' and (w1(31 downto 27) = "11000" or
                                      w1(31 downto 27) = "11001") else '0';
  pred_valid <= '1' when complete = '1' and unsigned(w1(31 downto 27)) >= 21
                         and unsigned(w1(31 downto 27)) <= 25 else '0';
  pred_pc <= w2(11 downto 0) when taken = '1' else seq_pc;

  process
    variable next_addr : natural;
    variable last_packet : if_id_t;
    procedure tick is
    begin
      wait for 4 ns;
      assert accepted /= '1' or req = '1' report "Unexpected acceptance" severity failure;
      if now < 480 ns then
        report "PC=" & to_hstring(fa) & " accept=" & std_logic'image(accepted) &
        " reply=" & std_logic'image(fv) & " fire=" & std_logic'image(fire) &
        " candidate=" & to_hstring(pc);
      end if;
      clk <= '1'; wait for 5 ns; clk <= '0'; wait for 1 ns;
    end;
    procedure jump(a : addr_t) is
    begin
      target <= a; recovery <= '1'; tick;
      assert q.valid = '0' and fa = a and partial = '0' severity failure;
      recovery <= '0';
    end;
    procedure expect(a, following : addr_t; op, operand : word_t) is
    begin
      assert q.valid = '1' and q.pc = a and q.seq_pc = following and
        q.w1 = op and q.w2 = operand report "Expected packet " & to_hstring(a) severity failure;
    end;
  begin
    reset <= '1'; tick;
    reset <= '0'; tick; tick;
    assert boot_v = '1' and running = '0' severity failure;
    tick;
    assert req_pc = x"00000100" and running = '1' and q.valid = '0' severity failure;
    tick; tick; expect(x"100",x"101",x"48000001",x"00000000");
    tick; assert partial = '1' and q.valid = '0' severity failure;
    tick; expect(x"101",x"103",x"90000000",x"08000000");
    tick; expect(x"103",x"104",x"50000000",x"00000000");
    tick; assert partial = '1' and redirect = '1' and req = '0' and resume = x"300" severity failure;
    tick; expect(x"104",x"106",x"C0000000",x"00000300");
    assert q.w2(11 downto 0) = x"300" and q.pred_valid = '1' and q.pred_taken = '1' and fa = x"300" severity failure;
    tick; tick; expect(x"300",x"301",x"38000000",x"00000000");
    tick; assert halt = '1' and fire = '0' and req = '0' severity failure;
    tick; assert q.valid = '0' and idle = '1' severity failure;

    -- Hold an occupied entry until both FIFO slots are reserved. Drain exactly those words.
    jump(x"200"); tick; tick; stall <= '1'; tick; tick;
    assert fa = x"203" and req = '0' and q.pc = x"200" severity failure;
    fence <= '1'; tick; stall <= '0'; tick;
    expect(x"201",x"202",x"00000000",x"00000000");
    tick; expect(x"202",x"203",x"00000000",x"00000000");
    tick; assert idle = '1' and q.valid = '0' and fa = x"203" severity failure;

    -- IRQ after W1 acceptance. DATA denies the missing W2 twice.
    fence <= '0'; jump(x"400"); tick; fence <= '1'; data_req <= '1'; tick;
    assert partial = '1' and req = '1' and fa = x"401" severity failure;
    tick; tick; assert fa = x"401" severity failure;
    data_req <= '0'; tick; assert req = '0' severity failure;
    tick; expect(x"400",x"402",x"90000000",x"D8000000");
    assert idle = '1' and fa = x"402" severity failure;
    fence <= '0'; tick; tick;
    assert partial = '1' severity failure;
    tick; expect(x"402",x"404",x"60000000",x"00000001");

    -- Hold a complete JMP behind an older packet, then flush the predicted path.
    jump(x"103"); tick; tick; stall <= '1'; tick; tick; tick;
    assert complete = '1' and redirect = '0' and q.pc = x"103" severity failure;
    stall <= '0'; tick;
    assert fa = x"300" and q.pc = x"104" and redirect = '0' severity failure;
    stall <= '1'; jump(x"400"); tick; tick;
    assert partial = '1' severity failure;
    jump(x"FFF"); stall <= '0'; tick;
    assert req_pc = x"00000000" severity failure;
    tick; expect(x"FFF",x"000",x"48000000",x"00000000");
    reset <= '1'; tick;
    assert q.valid = '0' and running = '0' and req = '0' severity failure;
    reset <= '0'; tick; tick;
    reset <= '1'; tick; -- cancel an accepted boot read
    assert running = '0' and boot_v = '0' severity failure;
    reset <= '0'; tick; tick; tick;
    assert req_pc = x"00000100" severity failure;

    -- Two adjacent long instructions, then a continuous short stream.
    jump(x"400"); tick; tick;
    assert q.valid = '0' severity failure;
    tick; expect(x"400",x"402",x"90000000",x"D8000000");
    tick; assert q.valid = '0' severity failure;
    tick; expect(x"402",x"404",x"60000000",x"00000001");
    for i in 16#404# to 16#423# loop
      tick;
      assert q.valid = '1' and unsigned(q.pc) = i severity failure;
    end loop;

    -- Deterministic scoreboard across independent MEM contention and ID holds.
    jump(x"600");
    next_addr := 16#600#;
    for i in 1 to 512 loop
      if i mod 7 < 3 then stall <= '1'; else stall <= '0'; end if;
      if i mod 11 < 4 then data_req <= '1'; else data_req <= '0'; end if;
      last_packet := q;
      wait for 1 ns;
      if consume = '1' then
        assert unsigned(q.pc) = next_addr report "Lost or repeated packet" severity failure;
        next_addr := next_addr + 1;
      end if;
      tick;
      if last_packet.valid = '1' and stall = '1' then
        assert q = last_packet report "Held packet changed" severity failure;
      end if;
    end loop;
    assert next_addr > 16#600# + 200 report "Insufficient progress" severity failure;
    report "Scoreboard packets consumed: " & integer'image(next_addr - 16#600#);
    report "PASS tb_fetch" severity note;
    wait;
  end process;
end architecture;
