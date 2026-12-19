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
  signal pending_w2 : std_logic_vector(17 downto 1);
  signal second : word_t;  -- consecutive words share the head address
  signal buffered, full : std_logic;  -- at least one word, both slots occupied
  signal have_header, available, long_start, save_header, pop : std_logic;
  signal squash, ready_packet, fire, redirect, issue : std_logic;
  signal start_pc, sequential : addr_t;
  signal room, need_w2 : std_logic;
begin
  -- Never let the local prediction suppress the word that produced it.
  squash <= reset or not run_enable or stop_if or recovery_valid or ifid_flush;
  arriving <= (resp_data, resp_address);
  head <= first when buffered = '1' else arriving;
  available <= '1' when buffered = '1' else fetchresp_valid;
  long_start <= '1' when have_header = '0' and is_two_word_instruction(head.value(31 downto 27)) else '0';
  save_header <= available and long_start and not squash;
  ready_packet <= available and not long_start and not squash;
  fire <= ready_packet and (not ifid_valid or id_consumes);
  pop <= save_header or fire;
  redirect <= fire and pred_valid and pred_taken;

  fetch_w1 <= header.value when have_header = '1' else head.value;
  -- A blocked head is either a one-word instruction or W2. A
  -- long header is always popped immediately. Thus the second
  -- slot always holds W1 and never needs to feed the W2 path.
  fetch_w2 <= (others => '0') when have_header = '0' else
              head.value(31 downto 18) & pending_w2 & head.value(0) when buffered = '1' else resp_data;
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
  fetch_idle <= '1' when buffered = '0' and have_header = '0' and fetchresp_valid = '0' else '0';

  -- A pop frees a slot immediately. With one queued word, a returning
  -- reply occupies the last slot unless that pop happens this cycle.
  room <= '1' when buffered = '0' or pop = '1' or
                   (full = '0' and fetchresp_valid = '0') else '0';
  need_w2 <= have_header and not available;
  issue <= room and not squash and not redirect and (not irq_fence or need_w2);
  fetch_req <= issue;

  storage : process(clk)
  begin
    if rising_edge(clk) then
      if squash = '1' or redirect = '1' then
        buffered <= '0';
        full <= '0';
        have_header <= '0';
      else
        if save_header = '1' then
          header <= head;
          have_header <= '1';
        elsif fire = '1' then
          have_header <= '0';
        end if;

        if full = '1' then
          -- The credit rule excludes a simultaneous reply here.
          if pop = '1' then
            first <= (second, sequential);
            full <= '0';
          end if;
        elsif buffered = '1' and pop = '0' then
          if fetchresp_valid = '1' then
            second <= arriving.value;
            full <= '1';
          end if;
        elsif fetchresp_valid = '1' and (buffered = '1' or pop = '0') then
          -- Replace a consumed head or save a blocked bypass word.
          first <= arriving;
          pending_w2 <= arriving.value(17 downto 1);
          buffered <= '1';
        else
          buffered <= '0';
        end if;
      end if;
      -- synthesis translate_off
      if squash = '0' then
        if buffered = '1' and full = '0' and pop = '0' and fetchresp_valid = '1' then
          assert resp_address = sequential report "Non-sequential FIFO reply" severity failure;
        end if;
        assert not (full = '1' and fetchresp_valid = '1') report "Unreserved reply" severity failure;
        if have_header = '1' and available = '1' then
          assert buffered = '0' or pending_w2 = head.value(17 downto 1)
            report "W2 bypass disagrees with queue head" severity failure;
          assert unsigned(head.addr) = unsigned(header.addr) + 1 report "Wrong W2 address" severity failure;
        end if;
      end if;
      -- synthesis translate_on
    end if;
  end process;
end architecture;
