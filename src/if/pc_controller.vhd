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
