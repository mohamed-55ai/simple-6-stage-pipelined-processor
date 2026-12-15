library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

entity pc_controller is
  port (
    clk, reset, boot_accepted, bootresp_valid : in std_logic;
    resp_data : in word_t;
    fetch_accepted, recovery_valid : in std_logic;
    recovery_pc : in addr_t;
    pred_redirect : in std_logic;
    pred_pc : in addr_t;
    req_pc : out word_t;
    fetch_address : out addr_t;
    boot_req, run_enable : out std_logic
  );
end entity;

architecture rtl of pc_controller is
  type state_t is (reset_hold, boot_request, boot_wait, running);
  signal state : state_t;
  signal pc : word_t;
begin
  req_pc <= pc;
  fetch_address <= pc(11 downto 0);
  boot_req <= '1' when state = boot_request and reset = '0' else '0';
  run_enable <= '1' when state = running and reset = '0' else '0';

  process(clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        state <= reset_hold;
        pc <= (others => '0');
      else
        case state is
          when reset_hold => state <= boot_request;
          when boot_request =>
            if boot_accepted = '1' then state <= boot_wait; end if;
          when boot_wait =>
            if bootresp_valid = '1' then
              pc <= x"00000" & resp_data(11 downto 0);
              state <= running;
            end if;
          when running =>
            if recovery_valid = '1' then
              pc <= x"00000" & recovery_pc;
            elsif pred_redirect = '1' then
              pc <= x"00000" & pred_pc;
            elsif fetch_accepted = '1' then
              pc <= x"00000" & std_logic_vector(unsigned(pc(11 downto 0)) + 1);
            end if;
        end case;
      end if;
    end if;
  end process;
end architecture;


library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

entity fetch_unit is
  port (
    clk, reset, run_enable, fetchresp_valid : in std_logic;
    resp_data : in word_t;
    resp_address : in addr_t;
    ifid_valid, id_consumes, stop_if, recovery_valid, ifid_flush, irq_fence : in std_logic;
    pred_pc : in addr_t;
    pred_taken, pred_valid : in std_logic;
    fetch_req, complete, packet_fire, pred_redirect, fetch_idle, partial_header : out std_logic;
    fetch_w1, fetch_w2 : out word_t;
    fetch_pc, seq_pc, admitted_next_pc : out addr_t
  );
end entity;

architecture rtl of fetch_unit is
  type entry_t is record
    value : word_t;
    addr : addr_t;
  end record;
  signal first, arriving, head, header : entry_t;
  signal second : word_t;  -- consecutive words share the head address
  signal count : natural range 0 to 2;
  signal have_header, available, long_start, save_header, pop : std_logic;
  signal squash, ready_packet, fire, redirect, issue : std_logic;
  signal start_pc, sequential : addr_t;
begin
  -- Never let the local prediction suppress the word that produced it.
  squash <= reset or not run_enable or stop_if or recovery_valid or ifid_flush;
  arriving <= (resp_data, resp_address);
  head <= first when count > 0 else arriving;
  available <= '1' when count > 0 else fetchresp_valid;
  long_start <= '1' when have_header = '0' and is_two_word_instruction(head.value(31 downto 27)) else '0';
  save_header <= available and long_start and not squash;
  ready_packet <= available and not long_start and not squash;
  fire <= ready_packet and (not ifid_valid or id_consumes);
  pop <= save_header or fire;
  redirect <= fire and pred_valid and pred_taken;

  fetch_w1 <= header.value when have_header = '1' else head.value;
  fetch_w2 <= head.value when have_header = '1' else (others => '0');
  start_pc <= header.addr when have_header = '1' else head.addr;
  -- The head is W2 for a long packet, W1 otherwise.
  sequential <= std_logic_vector(unsigned(head.addr) + 1);
  fetch_pc <= start_pc;
  seq_pc <= sequential;
  admitted_next_pc <= pred_pc when redirect = '1' else sequential;
  complete <= ready_packet;
  packet_fire <= fire;
  pred_redirect <= redirect;
  partial_header <= have_header;
  fetch_idle <= '1' when count = 0 and have_header = '0' and fetchresp_valid = '0' else '0';

  -- One registered reply slot. The current acceptance reserves space NEXT cycle.
  credits : process(count, fetchresp_valid, pop, squash, redirect, irq_fence, have_header, available)
    variable used : integer range -1 to 3;
  begin
    used := count;
    if fetchresp_valid = '1' then used := used + 1; end if;
    if pop = '1' then used := used - 1; end if;
    issue <= '0';
    if squash = '0' and redirect = '0' and used < 2 then
      if irq_fence = '0' or (have_header = '1' and available = '0') then
        issue <= '1';
      end if;
    end if;
  end process;
  fetch_req <= issue;

  storage : process(clk)
  begin
    if rising_edge(clk) then
      if squash = '1' or redirect = '1' then
        count <= 0;
        have_header <= '0';
      else
        if save_header = '1' then
          header <= head;
          have_header <= '1';
        elsif fire = '1' then
          have_header <= '0';
        end if;

        case count is
          when 0 =>
            -- A simultaneous pop consumes the bypassed word directly.
            if fetchresp_valid = '1' and pop = '0' then
              first <= arriving;
              count <= 1;
            end if;
          when 1 =>
            if pop = '1' then
              if fetchresp_valid = '1' then first <= arriving;
              else count <= 0;
              end if;
            elsif fetchresp_valid = '1' then
              second <= arriving.value;
              count <= 2;
            end if;
          when 2 =>
            if pop = '1' then
              first <= (second, sequential);
              if fetchresp_valid = '1' then second <= arriving.value;
              else count <= 1;
              end if;
            end if;
        end case;
      end if;
      -- synthesis translate_off
      if squash = '0' then
        if count = 1 and pop = '0' and fetchresp_valid = '1' then
          assert resp_address = sequential report "Non-sequential FIFO reply" severity failure;
        end if;
        assert not (count = 2 and fetchresp_valid = '1') report "Unreserved reply" severity failure;
        if have_header = '1' and available = '1' then
          assert unsigned(head.addr) = unsigned(header.addr) + 1 report "Wrong W2 address" severity failure;
        end if;
      end if;
      -- synthesis translate_on
    end if;
  end process;
end architecture;
