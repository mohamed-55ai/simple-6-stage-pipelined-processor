library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

-- Self-checking testbench: decoder (all 32 opcodes x both SWAP phases),
-- operand selection (diagram's B=F2/F3), register file + WB->ID bypass, SWAP issue,
-- ID/EX1 hold/flush.  Covers V10, V11, V15 (decode side), V24, V25 (ID side).
entity tb_decode_rf is
end entity tb_decode_rf;

architecture sim of tb_decode_rf is
    constant T : time := 10 ns;
    signal clk : std_logic := '0';
    signal done : boolean := false;

    ------------------------------------------------------------------
    -- decoder DUT
    ------------------------------------------------------------------
    signal d_op : opcode_t := (others => '0');
    signal d_valid, d_phase : std_logic := '0';
    signal o_mem_addr_sel, o_mem_wdata_sel, o_sp_we, o_sp_addr_sel : std_logic;
    signal o_sp_upd : sp_update_t;
    signal o_mrd, o_mwr, o_int, o_unc, o_rti, o_rr, o_hlt : std_logic;
    signal o_br : branch_type_t;
    signal o_src2, o_enz, o_enn, o_enc, o_shift, o_swap : std_logic;
    signal o_alu : alu_op_t;
    signal o_ior, o_iow, o_rw, o_m2r, o_use_rs, o_use_rt, o_asel, o_resv : std_logic;
    signal o_bsel : b_sel_t;

    ------------------------------------------------------------------
    -- id_stage DUT
    ------------------------------------------------------------------
    signal s_ifid : if_id_t := IF_ID_BUBBLE;
    signal s_kill, s_issue : std_logic := '0';
    signal s_rf_we : std_logic := '0';
    signal s_wb_rd : reg_id_t := "000";
    signal s_wb_data : word_t := (others => '0');
    signal s_next : id_ex1_t;
    signal s_cons, s_fire, s_phase, s_active, s_idv, s_hlt, s_ua, s_ub : std_logic;
    signal s_r1, s_r2 : reg_id_t;
    signal s_regs : reg_array_t;
    signal s_reset : std_logic := '1';

    ------------------------------------------------------------------
    -- id_ex1_register DUT
    ------------------------------------------------------------------
    signal r_reset, r_flush, r_load : std_logic := '0';
    signal r_d, r_q : id_ex1_t := ID_EX1_BUBBLE;

    ------------------------------------------------------------------
    -- independent expected-control table (written from CONTROL_TABLE.md)
    ------------------------------------------------------------------
    type exp_t is record
        rw, ua, ub, asel, mrd, mwr, ior, iow, m2r, unc, swp, enz, enn, enc,
        src2, spwe, isint, hlt, rti, rr, shift : std_logic;
        bsel : b_sel_t;
        alu  : alu_op_t;
        br   : branch_type_t;
    end record;

    function expected(op : natural; ph : std_logic) return exp_t is
        variable e : exp_t := (
            rw=>'0', ua=>'0', ub=>'0', asel=>'0', mrd=>'0', mwr=>'0',
            ior=>'0', iow=>'0', m2r=>'0', unc=>'0', swp=>'0', enz=>'0',
            enn=>'0', enc=>'0', src2=>'0', spwe=>'0', isint=>'0', hlt=>'0',
            rti=>'0', rr=>'0', shift=>'0', bsel=>'0', alu=>"0000", br=>"00");
    begin
        case op is
            when 16#01# => e.hlt := '1';
            when 16#02# => e.alu := ALU_SETC; e.enc := '1';
            when 16#03# => e.rw := '1'; e.m2r := '1'; e.ior := '1';
            when 16#04# => e.ub := '1'; e.iow := '1';
            when 16#05# => e.rw:='1'; e.ua:='1'; e.asel:='1'; e.alu:=ALU_NOT; e.enz:='1'; e.enn:='1';
            when 16#06# => e.rw:='1'; e.ua:='1'; e.asel:='1'; e.alu:=ALU_INC; e.enz:='1'; e.enn:='1'; e.enc:='1';
            when 16#07# => e.rw:='1'; e.ub:='1'; e.alu:=ALU_PASS_B;
            when 16#08# =>
                e.rw:='1'; e.swp:='1'; e.asel:='1';
                if ph = '0' then e.ua:='1'; e.ub:='1'; e.alu:=ALU_PASS_B;
                else e.alu:=ALU_PASS_A; end if;
            when 16#09# => e.rw:='1'; e.ua:='1'; e.ub:='1'; e.bsel:=B_SEL_F3; e.alu:=ALU_ADD; e.enz:='1'; e.enn:='1'; e.enc:='1';
            when 16#0A# => e.rw:='1'; e.ua:='1'; e.ub:='1'; e.bsel:=B_SEL_F3; e.alu:=ALU_SUB; e.enz:='1'; e.enn:='1'; e.enc:='1';
            when 16#0B# => e.rw:='1'; e.ua:='1'; e.ub:='1'; e.bsel:=B_SEL_F3; e.alu:=ALU_AND; e.enz:='1'; e.enn:='1';
            when 16#0C# => e.rw:='1'; e.ua:='1'; e.src2:='1'; e.alu:=ALU_ADD; e.enz:='1'; e.enn:='1'; e.enc:='1';
            when 16#0D# => e.ua:='1'; e.ub:='1'; e.asel:='1'; e.alu:=ALU_SUB; e.enz:='1'; e.enn:='1'; e.enc:='1';
            when 16#0E# => e.rw:='1'; e.ua:='1'; e.asel:='1'; e.src2:='1'; e.alu:=ALU_SHR; e.enz:='1'; e.enn:='1'; e.enc:='1'; e.shift:='1';
            when 16#0F# => e.rw:='1'; e.ua:='1'; e.asel:='1'; e.src2:='1'; e.alu:=ALU_SHL; e.enz:='1'; e.enn:='1'; e.enc:='1'; e.shift:='1';
            when 16#10# => e.ub:='1'; e.mwr:='1'; e.spwe:='1';
            when 16#11# => e.rw:='1'; e.m2r:='1'; e.mrd:='1'; e.spwe:='1';
            when 16#12# => e.rw:='1'; e.src2:='1'; e.alu:=ALU_PASS_B;
            when 16#13# => e.rw:='1'; e.m2r:='1'; e.ua:='1'; e.mrd:='1';
            when 16#14# => e.ua:='1'; e.ub:='1'; e.bsel:=B_SEL_F3; e.mwr:='1';
            when 16#15# => e.br := BR_JZ;
            when 16#16# => e.br := BR_JN;
            when 16#17# => e.br := BR_JC;
            when 16#18# => e.unc := '1';
            when 16#19# => e.unc:='1'; e.mwr:='1'; e.spwe:='1';
            when 16#1A# => e.mrd:='1'; e.spwe:='1'; e.rr:='1';
            when 16#1B# => e.isint := '1';
            when 16#1C# => e.mrd:='1'; e.spwe:='1'; e.rr:='1'; e.rti:='1';
            when others => null;      -- 00 NOP and reserved 1D..1F
        end case;
        return e;
    end function;

    function w(n : natural) return word_t is
    begin
        return std_logic_vector(to_unsigned(n, 32));
    end function;

    function pkt(w1, w2 : word_t) return if_id_t is
        variable p : if_id_t := IF_ID_BUBBLE;
    begin
        p.w1 := w1; p.w2 := w2; p.valid := '1';
        return p;
    end function;
begin
    clk <= not clk after T/2 when not done else '0';

    u_dec : entity work.opcode_decoder
        port map (opcode => d_op, valid => d_valid, swap_phase => d_phase,
            Mem_Addr_Sel => o_mem_addr_sel, Mem_WData_Sel => o_mem_wdata_sel,
            SP_WE => o_sp_we, SP_Update_Sel => o_sp_upd, SP_Addr_Sel => o_sp_addr_sel,
            Is_MEM_Read => o_mrd, Is_MEM_Write => o_mwr, Is_INT => o_int,
            Branch_Type => o_br, Is_Uncond => o_unc, Is_RTI => o_rti,
            Is_RET_RTI => o_rr, Is_HLT => o_hlt, ALU_Src2 => o_src2,
            ALU_Op => o_alu, En_Z => o_enz, En_N => o_enn, En_C => o_enc,
            Is_Shift => o_shift, Is_Swap => o_swap, IO_Read => o_ior,
            IO_Write => o_iow, RegWrite => o_rw, MemtoReg => o_m2r,
            Is_Use_Rs => o_use_rs, Is_Use_Rt => o_use_rt,
            Use_Rdst_As_Src1 => o_asel, B_Select => o_bsel, Is_Reserved => o_resv);

    u_id : entity work.id_stage
        port map (clk => clk, reset => s_reset, if_id => s_ifid, kill => s_kill,
            issue_ok => s_issue, rf_we => s_rf_we, wb_rd => s_wb_rd,
            wb_data => s_wb_data, id_ex1_next => s_next, id_consumes => s_cons,
            micro_fire => s_fire, swap_phase => s_phase, swap_active => s_active,
            id_valid => s_idv, id_is_hlt => s_hlt, id_use_a => s_ua,
            id_use_b => s_ub, id_rsrc1 => s_r1, id_rsrc2 => s_r2, regs => s_regs,
            ex_rsrc1 => "000", ex_rsrc2 => "000", ex_data1 => open, ex_data2 => open);

    u_reg : entity work.id_ex1_register
        port map (clk => clk, reset => r_reset, flush => r_flush,
                  load => r_load, d => r_d, q => r_q);

    main : process
        variable errs : natural := 0;
        variable e : exp_t;
        variable allv : std_logic_vector(33 downto 0);

        procedure chk(c : boolean; msg : string) is
        begin
            if not c then
                errs := errs + 1;
                report "FAIL: " & msg severity error;
            end if;
        end procedure;

        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure setrf(i : natural; v : word_t) is
        begin
            s_rf_we <= '1'; s_wb_rd <= std_logic_vector(to_unsigned(i, 3));
            s_wb_data <= v;
            tick;
            s_rf_we <= '0';
        end procedure;
    begin
        ----------------------------------------------------------------
        -- A. decoder: all 32 opcodes x both phases
        ----------------------------------------------------------------
        for ph in 0 to 1 loop
            for op in 0 to 31 loop
                d_op <= std_logic_vector(to_unsigned(op, 5));
                d_valid <= '1';
                if ph = 0 then d_phase <= '0'; else d_phase <= '1'; end if;
                wait for 1 ns;
                e := expected(op, d_phase);
                allv := o_mem_addr_sel & o_mem_wdata_sel & o_sp_we & o_sp_addr_sel & o_sp_upd &
                        o_mrd & o_mwr & o_int & o_unc & o_rti & o_rr & o_hlt & o_br &
                        o_src2 & o_enz & o_enn & o_enc & o_shift & o_swap & o_ior & o_iow &
                        o_rw & o_m2r & o_use_rs & o_use_rt & o_asel & o_resv & o_bsel & o_alu;
                chk(not is_x(allv), "X/U on decoder output op=" & integer'image(op));
                chk(o_rw = e.rw,   "RegWrite op=" & integer'image(op));
                chk(o_use_rs = e.ua, "UseA op=" & integer'image(op));
                chk(o_use_rt = e.ub, "UseB op=" & integer'image(op));
                chk(o_asel = e.asel, "A select op=" & integer'image(op));
                chk(o_bsel = e.bsel, "B select op=" & integer'image(op));
                chk(o_mrd = e.mrd,  "MemRead op=" & integer'image(op));
                chk(o_mwr = e.mwr,  "MemWrite op=" & integer'image(op));
                chk(o_ior = e.ior and o_iow = e.iow, "IO op=" & integer'image(op));
                chk(o_m2r = e.m2r,  "MemtoReg op=" & integer'image(op));
                chk(o_unc = e.unc,  "Is_Uncond op=" & integer'image(op));
                chk(o_swap = e.swp, "Is_Swap op=" & integer'image(op));
                chk(o_enz = e.enz and o_enn = e.enn and o_enc = e.enc, "flag masks op=" & integer'image(op));
                chk(o_src2 = e.src2, "ALU_Src2 op=" & integer'image(op));
                chk(o_alu = e.alu,  "ALU_Op op=" & integer'image(op));
                chk(o_br = e.br,    "Branch_Type op=" & integer'image(op));
                chk(o_sp_we = e.spwe, "SP_WE op=" & integer'image(op));
                chk(o_int = e.isint and o_hlt = e.hlt and o_rti = e.rti and o_rr = e.rr, "special flags op=" & integer'image(op));
                chk(o_shift = e.shift, "Is_Shift op=" & integer'image(op));
                chk((o_resv = '1') = (op >= 29), "Is_Reserved op=" & integer'image(op));
                -- mutual exclusions
                chk(not (o_mrd = '1' and o_mwr = '1'), "read and write both set op=" & integer'image(op));
            end loop;
        end loop;
        -- INT is controller-only: no pipeline read/write/SP update
        d_op <= OP_INT; d_phase <= '0'; wait for 1 ns;
        chk(o_mrd = '0' and o_mwr = '0' and o_sp_we = '0', "INT must not drive pipeline mem/SP controls");
        -- LDM / CMP side-effect rules
        d_op <= OP_LDM; wait for 1 ns;
        chk(o_enz = '0' and o_enn = '0' and o_enc = '0', "LDM must not write flags");
        d_op <= OP_CMP; wait for 1 ns;
        chk(o_rw = '0', "CMP must not write a GPR");
        -- invalid ID entry with stale opcode: safe controls
        d_op <= OP_ADD; d_valid <= '0'; wait for 1 ns;
        chk(o_rw = '0' and o_use_rs = '0' and o_enz = '0' and o_mwr = '0', "valid=0 must give bubble controls");

        ----------------------------------------------------------------
        -- B. id_stage: register file, bypass, operand selection
        ----------------------------------------------------------------
        s_reset <= '1'; tick; tick; s_reset <= '0';
        s_issue <= '1';
        for i in 0 to 7 loop
            setrf(i, x"A0000000" or w(16#111# * (i + 1)));   -- distinctive per register
        end loop;
        for i in 0 to 7 loop
            chk(s_regs(i) = (x"A0000000" or w(16#111# * (i + 1))), "RF write/read R" & integer'image(i));
        end loop;

        -- V10: OUT R4 -> B source is F2 = R4 (drawing)
        s_ifid <= pkt(x"20800000", x"00000000"); wait for 1 ns;
        chk(s_next.rsrc2 = "100" and s_ub = '1' and s_ua = '0', "V10 OUT R4 source ids/flags");
        chk(s_next.read_data2 = s_regs(4), "V10 OUT R4 data from R4");
        chk(s_next.ctrl.io_write = '1' and s_next.ctrl.reg_write = '0', "V10 OUT controls");
        -- V10: PUSH R4
        s_ifid <= pkt(x"80800000", x"00000000"); wait for 1 ns;
        chk(s_next.rsrc2 = "100" and s_ub = '1' and s_next.read_data2 = s_regs(4), "V10 PUSH R4 source");
        chk(s_next.ctrl.is_mem_write = '1' and s_next.ctrl.sp_update_sel = SP_UPD_DEC, "V10 PUSH controls");
        -- V11: STD R4,-4(R2): base F2=R2 on A, data F3=R4 on B
        s_ifid <= pkt(x"A0500000", x"FFFFFFFC"); wait for 1 ns;
        chk(s_next.rsrc1 = "010" and s_next.rsrc2 = "100", "V11 STD base=R2 data=R4");
        chk(s_ua = '1' and s_ub = '1', "V11 STD use flags");
        chk(s_next.read_data1 = s_regs(2) and s_next.read_data2 = s_regs(4), "V11 STD operand values");
        chk(s_next.w2 = x"FFFFFFFC" and s_next.ctrl.is_mem_write = '1', "V11 STD full W2 carried");
        -- ADD R1,R2,R3
        s_ifid <= pkt(x"494C0000", x"00000000"); wait for 1 ns;
        chk(s_next.rsrc1 = "010" and s_next.rsrc2 = "011" and s_next.rdst = "001", "ADD ids");
        -- MOV R5,R6
        s_ifid <= pkt(x"3DC00000", x"00000000"); wait for 1 ns;
        chk(s_next.rsrc2 = "110" and s_next.rdst = "101" and s_ua = '0' and s_ub = '1', "MOV R5,R6");
        -- CMP R1,R2
        s_ifid <= pkt(x"69400000", x"00000000"); wait for 1 ns;
        chk(s_next.rsrc1 = "001" and s_next.rsrc2 = "010" and s_next.ctrl.reg_write = '0', "CMP R1,R2");
        chk(s_next.en_z = '1' and s_next.en_n = '1' and s_next.en_c = '1', "CMP flags");
        -- V15: LDM R1,-1 and LDM R1,65535
        s_ifid <= pkt(x"91000000", x"FFFFFFFF"); wait for 1 ns;
        chk(s_next.w2 = x"FFFFFFFF" and s_next.alu_op = ALU_PASS_B and s_next.alu_src2 = ALU_SRC2_W2, "V15 LDM -1");
        chk(s_next.en_z = '0' and s_next.en_n = '0' and s_next.en_c = '0' and s_next.ctrl.reg_write = '1', "V15 LDM no flags");
        s_ifid <= pkt(x"91000000", x"0000FFFF"); wait for 1 ns;
        chk(s_next.w2 = x"0000FFFF", "V15 LDM 65535");
        -- R0 is an ordinary operand
        s_ifid <= pkt(x"49000000", x"00000000"); wait for 1 ns;   -- ADD R1,R0,R0
        chk(s_next.rsrc1 = "000" and s_next.rsrc2 = "000" and s_ua = '1' and s_ub = '1', "R0 as source");
        chk(s_next.read_data1 = s_regs(0), "R0 read");

        -- V24: WB write and ID read of the same register at the same edge
        s_ifid <= pkt(x"49480000", x"00000000"); wait for 1 ns;   -- ADD R1,R2,R2 (both ports R2)
        s_rf_we <= '1'; s_wb_rd <= "010"; s_wb_data <= x"DEADBEEF"; wait for 1 ns;
        chk(s_next.read_data1 = x"DEADBEEF" and s_next.read_data2 = x"DEADBEEF", "V24 bypass on both ports (R2)");
        s_ifid <= pkt(x"49000000", x"00000000"); wait for 1 ns;   -- ADD R1,R0,R0
        s_wb_rd <= "000"; s_wb_data <= x"CAFEF00D"; wait for 1 ns;
        chk(s_next.read_data1 = x"CAFEF00D" and s_next.read_data2 = x"CAFEF00D", "V24 bypass R0 both ports");
        s_rf_we <= '0'; wait for 1 ns;
        chk(s_next.read_data1 = s_regs(0), "no bypass when RF_WE=0");
        s_wb_rd <= "010"; s_wb_data <= x"DEADBEEF"; s_rf_we <= '1';
        tick; s_rf_we <= '0';
        chk(s_regs(2) = x"DEADBEEF" and s_regs(0) = (x"A0000000" or w(16#111#)), "RF holds only the enabled write");
        -- R0 is writable by a real producer
        setrf(0, x"12345678");
        chk(s_regs(0) = x"12345678", "R0 writable");
        -- WB data present but RF_WE=0 (NOP/CMP/invalid): no write
        s_wb_rd <= "011"; s_wb_data <= x"BADBAD00"; s_rf_we <= '0'; tick;
        chk(s_regs(3) /= x"BADBAD00", "no RF write without RF_WE");

        -- invalid IF/ID: no issue even with stale controls
        s_ifid <= IF_ID_BUBBLE; s_ifid.w1 <= x"494C0000"; wait for 1 ns;
        chk(s_fire = '0' and s_next.valid = '0' and s_next.ctrl.reg_write = '0', "invalid IF/ID -> bubble");
        chk(s_cons = '0', "invalid IF/ID consumes nothing");

        ----------------------------------------------------------------
        -- C. V25: SWAP issue phases (R1 <-> R2)
        ----------------------------------------------------------------
        setrf(1, x"00000010"); setrf(2, x"00000020");
        s_ifid <= pkt(x"41400000", x"00000000");        -- SWAP R1,R2
        s_issue <= '0'; wait for 1 ns;
        chk(s_fire = '0' and s_cons = '0' and s_phase = '0', "SWAP: denied issue does nothing");
        tick; tick;
        chk(s_phase = '0', "SWAP: phase does not advance on denied issue");
        s_issue <= '1'; wait for 1 ns;
        chk(s_fire = '1' and s_cons = '0' and s_next.valid = '1', "SWAP phase0 issues, does not consume");
        chk(s_next.alu_op = ALU_PASS_B and s_next.rdst = "001" and s_next.rsrc1 = "001" and s_next.rsrc2 = "010", "SWAP phase0 ids/op");
        chk(s_ua = '1' and s_ub = '1' and s_next.swap_phase = '0' and s_next.is_swap = '1', "SWAP phase0 flags");
        chk(s_next.read_data1 = x"00000010" and s_next.read_data2 = x"00000020", "SWAP phase0 operands");
        tick;
        chk(s_phase = '1' and s_active = '1', "SWAP phase advanced after one issue");
        chk(s_fire = '1' and s_cons = '1', "SWAP phase1 consumes");
        chk(s_next.alu_op = ALU_PASS_A and s_next.rdst = "010" and s_next.swap_phase = '1', "SWAP phase1 op/Rd=F2");
        chk(s_ua = '0' and s_ub = '0' and s_next.ctrl.reg_write = '1' and s_next.en_z = '0', "SWAP phase1 no fresh RF dependency, no flags");
        -- stall between phases: phase must hold, no consume
        s_issue <= '0'; wait for 1 ns;
        chk(s_cons = '0' and s_phase = '1', "SWAP stalled between phases");
        tick; tick;
        chk(s_phase = '1', "SWAP phase holds under stall");
        s_issue <= '1'; tick;
        chk(s_phase = '0', "SWAP phase returns to 0 after phase1");
        -- kill between phases clears phase
        s_ifid <= pkt(x"41400000", x"00000000"); wait for 1 ns;
        tick; chk(s_phase = '1', "second SWAP phase0 issued");
        s_kill <= '1'; tick; s_kill <= '0';
        chk(s_phase = '0', "kill clears SWAP phase");
        -- non-SWAP instruction consumes on first issue
        s_ifid <= pkt(x"494C0000", x"00000000"); wait for 1 ns;
        chk(s_cons = '1' and s_fire = '1', "ordinary instruction consumes on issue");
        s_kill <= '1'; wait for 1 ns;
        chk(s_fire = '0' and s_cons = '0', "kill suppresses issue/consume");
        s_kill <= '0';
        -- live HLT report
        s_ifid <= pkt(x"08000000", x"00000000"); wait for 1 ns;
        chk(s_hlt = '1' and s_next.ctrl.is_hlt = '1', "HLT detected in ID");
        s_ifid <= IF_ID_BUBBLE; s_ifid.w1 <= x"08000000"; wait for 1 ns;
        chk(s_hlt = '0', "stale HLT with Valid=0 ignored");

        ----------------------------------------------------------------
        -- D. ID/EX1 register: load, hold, flush-during-hold, reset
        ----------------------------------------------------------------
        r_reset <= '1'; tick; r_reset <= '0';
        chk(r_q.valid = '0', "ID/EX1 reset clears Valid");
        r_d <= ID_EX1_BUBBLE;
        r_d.valid <= '1'; r_d.read_data1 <= x"11111111"; r_d.read_data2 <= x"22222222";
        r_d.w2 <= x"89ABCDEF"; r_d.rsrc1 <= "101"; r_d.rsrc2 <= "110"; r_d.rdst <= "011";
        r_d.ctrl.reg_write <= '1';
        r_load <= '1'; tick;
        chk(r_q.valid = '1' and r_q.read_data1 = x"11111111" and r_q.w2 = x"89ABCDEF"
            and r_q.rsrc1 = "101" and r_q.rsrc2 = "110" and r_q.rdst = "011"
            and r_q.ctrl.reg_write = '1', "ID/EX1 load");
        r_d <= ID_EX1_BUBBLE; r_d.read_data1 <= x"FFFFFFFF"; r_load <= '0';
        tick; tick; tick;
        chk(r_q.read_data1 = x"11111111" and r_q.valid = '1', "ID/EX1 hold keeps payload");
        r_flush <= '1'; tick; r_flush <= '0';
        chk(r_q.valid = '0', "ID/EX1 flush clears Valid even with Load=0");
        chk(r_q.read_data1 = x"11111111", "ID/EX1 flush does not needlessly zero payload");
        r_load <= '1'; r_d.valid <= '0'; tick;          -- bubble
        chk(r_q.valid = '0', "ID/EX1 bubble load");
        r_d.valid <= '1'; r_flush <= '1'; tick; r_flush <= '0';
        chk(r_q.valid = '0', "ID/EX1 flush beats load");
        r_reset <= '1'; tick; r_reset <= '0';
        chk(r_q.valid = '0' and r_q.ctrl.reg_write = '0', "ID/EX1 reset beats everything");

        if errs = 0 then
            report "TB_DECODE_RF: ALL CHECKS PASSED" severity note;
        else
            report "TB_DECODE_RF: " & integer'image(errs) & " FAILURES" severity failure;
        end if;
        done <= true;
        wait;
    end process;
end architecture sim;
