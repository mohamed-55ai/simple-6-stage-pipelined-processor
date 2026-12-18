library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity if_id_register is
  port (
    clk, reset, ifid_flush, packet_fire, id_consumes : in std_logic;
    candidate : in if_id_t;
    packet : out if_id_t
  );
end entity;

architecture rtl of if_id_register is
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if reset = '1' or ifid_flush = '1' then
        packet.valid <= '0';
      elsif packet_fire = '1' then
        -- synthesis translate_off
        assert candidate.valid = '1' report "Incomplete packet on admission" severity failure;
        -- synthesis translate_on
        packet <= candidate;
      elsif id_consumes = '1' then
        packet.valid <= '0';
      end if;
    end if;
  end process;
end architecture;


library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity id_ex1_register is
    port (
        clk   : in  std_logic;
        reset : in  std_logic;
        flush : in  std_logic;           -- directed instruction flush
        load  : in  std_logic;           -- Register_Load (HDU advance/bubble)
        d     : in  id_ex1_t;
        q     : out id_ex1_t
    );
end entity id_ex1_register;

architecture rtl of id_ex1_register is
    signal r : id_ex1_t := ID_EX1_BUBBLE;
begin
    process (clk)
    begin
        if rising_edge(clk) then
            -- These wide payload fields are consumed only for a valid entry.
            -- Let a concurrent load update them while reset/flush invalidates it.
            if load = '1' then
                r.pc <= d.pc;
                r.seq_pc <= d.seq_pc;
                r.read_data1 <= d.read_data1;
                r.read_data2 <= d.read_data2;
                r.w2 <= d.w2;
            end if;

            -- Keep valid and architectural controls at their original priority.
            if reset = '1' then
                r.valid <= '0';
                r.ctrl.reg_write <= '0';  -- preserve the reset contract
            elsif flush = '1' then
                r.valid <= '0';
            elsif load = '1' then
                r.pred_taken <= d.pred_taken;
                r.pred_valid <= d.pred_valid;
                r.int_idx <= d.int_idx;
                r.use_a <= d.use_a;
                r.use_b <= d.use_b;
                r.rsrc1 <= d.rsrc1;
                r.rsrc2 <= d.rsrc2;
                r.rdst <= d.rdst;
                r.alu_op <= d.alu_op;
                r.alu_src2 <= d.alu_src2;
                r.en_c <= d.en_c;
                r.en_z <= d.en_z;
                r.en_n <= d.en_n;
                r.is_shift <= d.is_shift;
                r.is_swap <= d.is_swap;
                r.swap_phase <= d.swap_phase;
                r.branch_type <= d.branch_type;
                r.ctrl <= d.ctrl;
                r.valid <= d.valid;       -- d.valid = '0' inserts a bubble
            end if;
        end if;
    end process;
    q <= r;
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Typed EX1/EX2 boundary. Flush/reset beat load; a replacement load beats consume.
entity ex1_ex2_register is
  port (
    clk, rst, flush, load, consume, valid_in : in std_logic;
    data_in  : in ex1_ex2_t;
    data_out : out ex1_ex2_t
  );
end entity ex1_ex2_register;

architecture rtl of ex1_ex2_register is
  signal q : ex1_ex2_t := EX1_EX2_BUBBLE;
begin
  data_out <= q;
  process (clk)
    variable next_q : ex1_ex2_t;
  begin
    if rising_edge(clk) then
      if rst = '1' or flush = '1' then
        q.valid <= '0';
      elsif load = '1' then
        next_q := data_in;
        next_q.valid := valid_in;
        q <= next_q;
      elsif consume = '1' then
        q.valid <= '0';
      end if;
    end if;
  end process;
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Typed EX2/MEM boundary. Flush/reset beat load; a replacement load beats consume.
entity ex2_mem_register is
  port (
    clk, rst, flush, load, consume, valid_in : in std_logic;
    data_in  : in ex2_mem_t;
    data_out : out ex2_mem_t
  );
end entity ex2_mem_register;

architecture rtl of ex2_mem_register is
  signal q : ex2_mem_t := EX2_MEM_BUBBLE;
begin
  data_out <= q;
  process (clk)
    variable next_q : ex2_mem_t;
  begin
    if rising_edge(clk) then
      if rst = '1' or flush = '1' then
        q.valid <= '0';
      elsif load = '1' then
        next_q := data_in;
        next_q.valid := valid_in;
        q <= next_q;
      elsif consume = '1' then
        q.valid <= '0';
      end if;
    end if;
  end process;
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- MEM/WB storage plus the separate one-shot completion bit.
--   Reset / directed Flush : Valid <= 0, committed <= 0
--   Load (replacement)     : payload <= d, committed <= 0 (old bit can never
--                            leak into the new occupant, even if the old one
--                            commits on the same edge)
--   Hold                   : payload retained (forwarding stays available);
--                            committed set when commit_now fires.
entity mem_wb_register is
    port (
        clk        : in  std_logic;
        reset      : in  std_logic;
        flush      : in  std_logic;
        load       : in  std_logic;
        d          : in  mem_wb_t;
        commit_now : in  std_logic;      -- WB_Commit event for current occupant
        q          : out mem_wb_t;
        committed  : out std_logic
    );
end entity mem_wb_register;

architecture rtl of mem_wb_register is
    signal r   : mem_wb_t := MEM_WB_BUBBLE;
    signal done : std_logic := '0';
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                r.valid <= '0';
                done <= '0';
            elsif flush = '1' then
                r.valid <= '0';
                done    <= '0';
            elsif load = '1' then
                r    <= d;
                done <= '0';
            elsif commit_now = '1' then
                done <= '1';
            end if;
        end if;
    end process;
    q <= r;
    committed <= done;
end architecture rtl;
