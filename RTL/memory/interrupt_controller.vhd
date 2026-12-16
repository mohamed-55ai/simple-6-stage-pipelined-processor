library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity frame_vector_path is
    port (
        saved_ccr          : in  std_logic_vector(3 downto 0);
        saved_return_pc    : in  std_logic_vector(11 downto 0);
        int_idx            : in  std_logic;
        vector_select      : in  std_logic_vector(1 downto 0);
        l_s_addr           : in  std_logic_vector(11 downto 0);
        sp_mem_addr        : in  std_logic_vector(11 downto 0);
        mem_addr_select    : in  std_logic_vector(1 downto 0);
        st_data            : in  std_logic_vector(31 downto 0);
        seq_pc             : in  std_logic_vector(11 downto 0);
        int_frame          : out std_logic_vector(31 downto 0);
        vector_addr        : out std_logic_vector(11 downto 0);
        mem_addr           : out std_logic_vector(11 downto 0);
        mem_wdata_select   : in  std_logic_vector(1 downto 0);
        mem_wdata          : out std_logic_vector(31 downto 0);
        ram_read_data      : in  std_logic_vector(31 downto 0);
        rti_pc             : out std_logic_vector(11 downto 0);
        rti_ccr            : out std_logic_vector(3 downto 0)
    );
end entity frame_vector_path;

architecture rtl of frame_vector_path is
    signal vector_addr_int : std_logic_vector(11 downto 0);
    signal int_frame_int   : std_logic_vector(31 downto 0);
begin
    int_frame_int <= x"0000" & saved_ccr & saved_return_pc;
    int_frame <= int_frame_int;
    vector_addr <= vector_addr_int;
    rti_pc <= ram_read_data(11 downto 0);
    rti_ccr <= '0' & ram_read_data(14 downto 12);

    process (vector_select, int_idx)
    begin
        case vector_select is
            when "00" => vector_addr_int <= (others => '0');
            when "01" => vector_addr_int <= std_logic_vector(to_unsigned(1, 12));
            when "10" =>
                if int_idx = '1' then
                    vector_addr_int <= std_logic_vector(to_unsigned(3, 12));
                else
                    vector_addr_int <= std_logic_vector(to_unsigned(2, 12));
                end if;
            when others => vector_addr_int <= (others => '0');
        end case;
    end process;

    process (mem_addr_select, l_s_addr, sp_mem_addr, vector_addr_int)
    begin
        mem_addr <= l_s_addr;
        case mem_addr_select is
            when "00" => mem_addr <= l_s_addr;
            when "01" => mem_addr <= sp_mem_addr;
            when "10" => mem_addr <= vector_addr_int;
            when others => mem_addr <= (others => '0');
        end case;
    end process;

    process (mem_wdata_select, st_data, seq_pc, int_frame_int)
    begin
        mem_wdata <= st_data;
        case mem_wdata_select is
            when "00" => mem_wdata <= st_data;
            when "01" => mem_wdata <= x"00000" & seq_pc;
            when "10" => mem_wdata <= int_frame_int;
            when others => mem_wdata <= (others => '0');
        end case;
    end process;
end architecture rtl;


library ieee;
use ieee.std_logic_1164.all;

entity interrupt_controller is
    port (
        clk                    : in  std_logic;
        reset                  : in  std_logic;
        older_kill             : in  std_logic;
        sw_int_valid           : in  std_logic;
        sw_int_seq_pc          : in  std_logic_vector(11 downto 0);
        sw_int_idx             : in  std_logic;
        current_ccr            : in  std_logic_vector(3 downto 0);
        intr                   : in  std_logic;
        final_halted           : in  std_logic;
        stages_empty           : in  std_logic;
        fetch_idle             : in  std_logic;
        partial_header         : in  std_logic;
        w1_outstanding         : in  std_logic;
        boot_pc_load           : in  std_logic;
        boot_pc                : in  std_logic_vector(11 downto 0);
        packet_fire            : in  std_logic;
        candidate_seq_pc       : in  std_logic_vector(11 downto 0);
        candidate_pred_taken   : in  std_logic;
        candidate_pred_pc      : in  std_logic_vector(11 downto 0);
        older_recovery_valid   : in  std_logic;
        older_recovery_pc      : in  std_logic_vector(11 downto 0);
        int_write_accepted     : in  std_logic;
        int_read_accepted      : in  std_logic;
        int_resp_valid         : in  std_logic;
        int_resp_data          : in  std_logic_vector(31 downto 0);
        int_busy               : out std_logic;
        int_active             : out std_logic;
        irq_drain              : out std_logic;
        irq_allow_w2           : out std_logic;
        int_write_req          : out std_logic;
        int_read_req           : out std_logic;
        int_sp_we              : out std_logic;
        int_sp_addr_sel        : out std_logic;
        int_sp_update_sel      : out std_logic_vector(1 downto 0);
        int_sp_commit          : out std_logic;
        int_vector_select      : out std_logic_vector(1 downto 0);
        int_idx_saved          : out std_logic;
        saved_return_pc        : out std_logic_vector(11 downto 0);
        saved_ccr              : out std_logic_vector(3 downto 0);
        int_load_pc            : out std_logic;
        int_load_pc_value      : out std_logic_vector(11 downto 0);
        sw_int_consume         : out std_logic;
        drain_resume_pc        : out std_logic_vector(11 downto 0);
        irq_pending            : out std_logic
    );
end entity interrupt_controller;

architecture rtl of interrupt_controller is
    type state_t is (IDLE, PUSH_FRAME, READ_VECTOR, WAIT_VECTOR, COMPLETE);
    signal state                 : state_t;
    -- Five phases need only three state bits. Keep the extracted FSM binary
    -- so its control state does not consume five one-hot registers.
    attribute enum_encoding : string;
    attribute enum_encoding of state_t : type is "000 001 010 011 100";
    signal irq_meta              : std_logic;
    signal irq_sync              : std_logic;
    signal irq_sync_d            : std_logic;
    signal irq_pending_reg       : std_logic;
    signal drain_active          : std_logic;
    -- Reuse one PC register by FSM phase: admission frontier/IRQ return PC,
    -- then vector target during COMPLETE. Separate saved/vector PC registers
    -- would duplicate 12 state bits without overlapping lifetimes.
    signal resume_pc_reg         : std_logic_vector(11 downto 0);
    -- CCR[3] is reserved and architecturally zero; storing only Z/N/C saves one flop.
    signal saved_ccr_reg         : std_logic_vector(2 downto 0);
    signal saved_idx_reg         : std_logic;
    signal servicing_external_irq : std_logic;
    signal irq_rise              : std_logic;
    signal sw_int_start          : std_logic;
    signal irq_service_start     : std_logic;
    signal controller_active     : std_logic;
    signal candidate_next_pc     : std_logic_vector(11 downto 0);
    signal irq_drain_int         : std_logic;
    signal int_write_req_int     : std_logic;
    signal int_read_req_int      : std_logic;
begin
    irq_rise <= irq_sync and not irq_sync_d;
    sw_int_start <= '1' when reset = '0' and state = IDLE and sw_int_valid = '1'
                    and older_kill = '0' else '0';
    irq_service_start <= '1' when reset = '0' and state = IDLE and irq_pending_reg = '1'
                         and drain_active = '1' and sw_int_start = '0'
                         and final_halted = '0' and stages_empty = '1'
                         and fetch_idle = '1' and partial_header = '0'
                         and w1_outstanding = '0' else '0';
    controller_active <= '1' when reset = '0'
                         and (state /= IDLE or sw_int_start = '1'
                              or irq_service_start = '1') else '0';

    candidate_next_pc <= candidate_pred_pc when candidate_pred_taken = '1'
                         else candidate_seq_pc;

    int_busy <= controller_active;
    int_active <= controller_active;
    irq_drain_int <= '1' when reset = '0' and irq_pending_reg = '1' and state = IDLE
                     and final_halted = '0' else '0';
    irq_drain <= irq_drain_int;
    irq_allow_w2 <= '1' when irq_drain_int = '1'
                    and (partial_header = '1' or w1_outstanding = '1')
                    else '0';
    irq_pending <= irq_pending_reg;

    int_write_req_int <= '1' when reset = '0' and state = PUSH_FRAME else '0';
    int_read_req_int <= '1' when reset = '0' and state = READ_VECTOR else '0';
    int_write_req <= int_write_req_int;
    int_read_req <= int_read_req_int;
    int_sp_we <= int_write_req_int;
    int_sp_addr_sel <= '0';
    int_sp_update_sel <= "10";
    int_sp_commit <= '1' when reset = '0' and state = PUSH_FRAME
                     and int_write_accepted = '1' else '0';
    int_vector_select <= "01" when servicing_external_irq = '1' and state /= IDLE
                         else "10" when state /= IDLE
                         else "00";
    int_idx_saved <= saved_idx_reg;
    -- Return context is consumed by the frame write; vector PC is consumed in COMPLETE.
    saved_return_pc <= resume_pc_reg;
    saved_ccr <= '0' & saved_ccr_reg;
    int_load_pc <= '1' when reset = '0' and state = COMPLETE else '0';
    int_load_pc_value <= resume_pc_reg;
    sw_int_consume <= '1' when reset = '0' and state = COMPLETE
                      and servicing_external_irq = '0' else '0';
    -- The same frontier tracks accepted packets and recovery during drain.
    -- drain_active keeps the original one-cycle qualification for IRQ service.
    drain_resume_pc <= resume_pc_reg;

    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                irq_meta <= '0';
                irq_sync <= '0';
                irq_sync_d <= '0';
                irq_pending_reg <= '0';
            else
                irq_meta <= intr;
                irq_sync <= irq_meta;
                irq_sync_d <= irq_sync;
                if irq_rise = '1' then
                    irq_pending_reg <= '1';
                elsif irq_service_start = '1' then
                    irq_pending_reg <= '0';
                end if;
            end if;
        end if;
    end process;

    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                drain_active <= '0';
            else
                -- A software INT can redirect the PC while an IRQ is draining.
                -- Restart drain from the new admission frontier after vector fetch.
                if sw_int_start = '1' or irq_service_start = '1' or irq_pending_reg = '0' then
                    drain_active <= '0';
                elsif irq_drain_int = '1' then
                    drain_active <= '1';
                end if;
            end if;
        end if;
    end process;

    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                state <= IDLE;
                resume_pc_reg <= (others => '0');
                saved_ccr_reg <= (others => '0');
                saved_idx_reg <= '0';
                servicing_external_irq <= '0';
            else
                case state is
                    when IDLE =>
                        if sw_int_start = '1' then
                            resume_pc_reg <= sw_int_seq_pc;
                            saved_ccr_reg <= current_ccr(2 downto 0);
                            saved_idx_reg <= sw_int_idx;
                            servicing_external_irq <= '0';
                            state <= PUSH_FRAME;
                        elsif irq_service_start = '1' then
                            saved_ccr_reg <= current_ccr(2 downto 0);
                            saved_idx_reg <= '0';
                            servicing_external_irq <= '1';
                            state <= PUSH_FRAME;
                        elsif boot_pc_load = '1' then
                            resume_pc_reg <= boot_pc;
                        elsif older_recovery_valid = '1' then
                            resume_pc_reg <= older_recovery_pc;
                        elsif packet_fire = '1' then
                            resume_pc_reg <= candidate_next_pc;
                        end if;
                    when PUSH_FRAME =>
                        if int_write_accepted = '1' then
                            state <= READ_VECTOR;
                        end if;
                    when READ_VECTOR =>
                        if int_read_accepted = '1' then
                            state <= WAIT_VECTOR;
                        end if;
                    when WAIT_VECTOR =>
                        if int_resp_valid = '1' then
                            -- The stack write has completed. The vector is now
                            -- the next PC, even if a second IRQ is pending.
                            resume_pc_reg <= int_resp_data(11 downto 0);
                            state <= COMPLETE;
                        end if;
                    when COMPLETE =>
                        if older_recovery_valid = '1' then
                            resume_pc_reg <= older_recovery_pc;
                        end if;
                        state <= IDLE;
                        servicing_external_irq <= '0';
                end case;
            end if;
        end if;
    end process;
end architecture rtl;
