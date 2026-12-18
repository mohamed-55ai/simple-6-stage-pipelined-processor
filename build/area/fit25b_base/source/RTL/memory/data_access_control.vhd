library ieee;
use ieee.std_logic_1164.all;

entity data_access_control is
    port (
        clk                  : in  std_logic;
        reset                : in  std_logic;
        mem_valid            : in  std_logic;
        mem_advance          : in  std_logic;
        older_kill           : in  std_logic;
        int_active           : in  std_logic;
        is_mem_read          : in  std_logic;
        is_mem_write         : in  std_logic;
        data_addr            : in  std_logic_vector(11 downto 0);
        data_wdata           : in  std_logic_vector(31 downto 0);
        sp_we                : in  std_logic;
        data_read_accepted   : in  std_logic;
        write_accepted       : in  std_logic;
        data_resp_valid      : in  std_logic;
        data_resp_addr       : in  std_logic_vector(11 downto 0);
        data_resp_data       : in  std_logic_vector(31 downto 0);
        data_read_req        : out std_logic;
        data_write_req       : out std_logic;
        mem_data_stall       : out std_logic;
        mem_load_data        : out std_logic_vector(31 downto 0);
        pipe_sp_commit       : out std_logic
    );
end entity data_access_control;

architecture rtl of data_access_control is
    signal read_pending       : std_logic;
    signal read_done_latched  : std_logic;
    signal write_done_latched : std_logic;
    signal stack_commit_done : std_logic;
    signal pending_addr       : std_logic_vector(11 downto 0);
    signal latched_rdata      : std_logic_vector(31 downto 0);
    signal live_pipe          : std_logic;
    signal read_response_match: std_logic;
    signal read_complete      : std_logic;
    signal write_complete     : std_logic;
    signal stall_int          : std_logic;
    signal sp_complete_event  : std_logic;
begin
    live_pipe <= mem_valid and not older_kill and not int_active and not reset;
    data_read_req <= '1' when live_pipe = '1' and is_mem_read = '1'
                     and is_mem_write = '0' and read_pending = '0'
                     and read_done_latched = '0' else '0';
    data_write_req <= '1' when live_pipe = '1' and is_mem_write = '1'
                      and is_mem_read = '0' and write_done_latched = '0' else '0';

    read_response_match <= '1' when read_pending = '1'
                           and data_resp_valid = '1'
                           and data_resp_addr = pending_addr else '0';
    read_complete <= read_done_latched or read_response_match;
    write_complete <= write_done_latched or write_accepted;

    process (live_pipe, is_mem_read, is_mem_write, read_complete, write_complete)
    begin
        stall_int <= '0';
        if live_pipe = '1' then
            if is_mem_read = '1' and read_complete = '0' then
                stall_int <= '1';
            end if;
            if is_mem_write = '1' and write_complete = '0' then
                stall_int <= '1';
            end if;
        end if;
    end process;
    mem_data_stall <= stall_int;

    process (read_done_latched, latched_rdata, read_response_match, data_resp_data)
    begin
        mem_load_data <= (others => '0');
        if read_done_latched = '1' then
            mem_load_data <= latched_rdata;
        elsif read_response_match = '1' then
            mem_load_data <= data_resp_data;
        end if;
    end process;

    sp_complete_event <= '1' when live_pipe = '1' and sp_we = '1'
                         and stack_commit_done = '0'
                         and ((is_mem_write = '1' and write_accepted = '1'
                               and write_done_latched = '0')
                              or (is_mem_read = '1' and read_complete = '1'))
                         else '0';
    pipe_sp_commit <= sp_complete_event;

    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                read_pending       <= '0';
                read_done_latched  <= '0';
                write_done_latched <= '0';
                stack_commit_done  <= '0';
                pending_addr       <= (others => '0');
                latched_rdata      <= (others => '0');
            elsif older_kill = '1' or mem_valid = '0' or int_active = '1' then
                read_pending       <= '0';
                read_done_latched  <= '0';
                write_done_latched <= '0';
                stack_commit_done  <= '0';
            elsif mem_advance = '1' and stall_int = '0' then
                read_pending       <= '0';
                read_done_latched  <= '0';
                write_done_latched <= '0';
                stack_commit_done  <= '0';
            else
                if data_read_accepted = '1' and read_pending = '0'
                   and read_done_latched = '0' then
                    read_pending <= '1';
                    pending_addr <= data_addr;
                end if;

                if read_response_match = '1' then
                    read_pending      <= '0';
                    read_done_latched <= '1';
                    latched_rdata     <= data_resp_data;
                end if;

                if write_accepted = '1' and write_done_latched = '0'
                   and is_mem_write = '1' then
                    write_done_latched <= '1';
                end if;

                if sp_complete_event = '1' then
                    stack_commit_done <= '1';
                end if;
            end if;
        end if;
    end process;
end architecture rtl;