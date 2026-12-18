library ieee;
use ieee.std_logic_1164.all;

entity hazard_control is
    generic (
        g_in_forward_from_ex1_ex2 : boolean := false
    );
    port (
        if_id_valid             : in  std_logic;
        if_id_rsrc1             : in  std_logic_vector(2 downto 0);
        if_id_rsrc2             : in  std_logic_vector(2 downto 0);
        if_id_use_a             : in  std_logic;
        if_id_use_b             : in  std_logic;
        id_is_serializing       : in  std_logic;
        id_is_swap              : in  std_logic;
        swap_phase              : in  std_logic;
        id_micro_ready          : in  std_logic;
        id_ex1_valid            : in  std_logic;
        id_ex1_rd               : in  std_logic_vector(2 downto 0);
        id_ex1_regwrite         : in  std_logic;
        id_ex1_is_mem_read      : in  std_logic;
        id_ex1_io_read          : in  std_logic;
        id_ex1_is_serializing   : in  std_logic;
        ex1_ex2_valid           : in  std_logic;
        ex1_ex2_rd              : in  std_logic_vector(2 downto 0);
        ex1_ex2_regwrite        : in  std_logic;
        ex1_ex2_is_mem_read     : in  std_logic;
        ex1_ex2_io_read         : in  std_logic;
        ex1_ex2_is_serializing  : in  std_logic;
        ex2_mem_valid           : in  std_logic;
        ex2_mem_rd              : in  std_logic_vector(2 downto 0);
        ex2_mem_regwrite        : in  std_logic;
        ex2_mem_is_mem_read     : in  std_logic;
        ex2_mem_io_read         : in  std_logic;
        ex2_mem_result_ready    : in  std_logic;
        ex2_mem_is_serializing  : in  std_logic;
        mem_data_stall          : in  std_logic;
        int_busy                : in  std_logic;
        stop_if                 : in  std_logic;
        wb_return_commit        : in  std_logic;
        mem_int_recovery        : in  std_logic;
        ex2_branch_recovery     : in  std_logic;
        if_predicted_redirect   : in  std_logic;
        if_id_advance           : out std_logic;
        id_ex1_advance          : out std_logic;
        ex1_ex2_advance         : out std_logic;
        ex2_mem_advance         : out std_logic;
        mem_wb_advance          : out std_logic;
        if_id_flush             : out std_logic;
        id_ex1_flush            : out std_logic;
        ex1_ex2_flush           : out std_logic;
        ex2_mem_flush           : out std_logic;
        mem_wb_flush            : out std_logic;
        fetch_flush             : out std_logic;
        id_micro_fire           : out std_logic;
        id_consumes             : out std_logic;
        id_insert_bubble        : out std_logic;
        hazard_stall            : out std_logic
    );
end entity hazard_control;

architecture rtl of hazard_control is
    signal raw_stall_int        : std_logic;
    signal serial_stall_int     : std_logic;
    signal global_hold          : std_logic;
    signal wb_wins              : std_logic;
    signal mem_int_wins         : std_logic;
    signal ex2_branch_wins      : std_logic;
    signal if_pred_wins         : std_logic;
    signal recovery_kills_id    : std_logic;
    signal any_older_valid      : std_logic;
    signal older_serializing    : std_logic;
    signal id_ready             : std_logic;
    signal can_advance_ifid     : std_logic;
    signal id_micro_fire_int    : std_logic;
    signal id_consumes_int      : std_logic;
begin
    global_hold <= mem_data_stall or int_busy;

    wb_wins <= wb_return_commit;
    mem_int_wins <= mem_int_recovery and not wb_return_commit;
    ex2_branch_wins <= ex2_branch_recovery
                       and not wb_return_commit and not mem_int_recovery;
    if_pred_wins <= if_predicted_redirect
                    and not wb_return_commit and not mem_int_recovery
                    and not ex2_branch_recovery;
    recovery_kills_id <= wb_wins or mem_int_wins or ex2_branch_wins;

    if_id_flush <= recovery_kills_id;
    id_ex1_flush <= recovery_kills_id;
    ex1_ex2_flush <= wb_wins or mem_int_wins;
    ex2_mem_flush <= wb_wins;
    mem_wb_flush <= '0';
    fetch_flush <= wb_wins or mem_int_wins or ex2_branch_wins or if_pred_wins;

    any_older_valid <= id_ex1_valid or ex1_ex2_valid or ex2_mem_valid;
    older_serializing <= (id_ex1_valid and id_ex1_is_serializing)
                         or (ex1_ex2_valid and ex1_ex2_is_serializing)
                         or (ex2_mem_valid and ex2_mem_is_serializing);

    process (if_id_valid, if_id_rsrc1, if_id_rsrc2, if_id_use_a, if_id_use_b,
             id_ex1_valid, id_ex1_rd, id_ex1_regwrite, id_ex1_is_mem_read,
             id_ex1_io_read, ex1_ex2_valid, ex1_ex2_rd, ex1_ex2_regwrite,
             ex1_ex2_is_mem_read, ex1_ex2_io_read, ex2_mem_valid, ex2_mem_rd,
             ex2_mem_regwrite, ex2_mem_is_mem_read, ex2_mem_io_read,
             ex2_mem_result_ready)
        variable match_a : boolean;
        variable match_b : boolean;
    begin
        raw_stall_int <= '0';
        match_a := false;
        match_b := false;

        if if_id_valid = '1' then
            if if_id_use_a = '1' then
                if id_ex1_valid = '1' and id_ex1_regwrite = '1'
                   and if_id_rsrc1 = id_ex1_rd
                   and (id_ex1_is_mem_read = '1'
                        or (id_ex1_io_read = '1'
                            and not g_in_forward_from_ex1_ex2)) then
                    match_a := true;
                end if;
                if ex1_ex2_valid = '1' and ex1_ex2_regwrite = '1'
                   and if_id_rsrc1 = ex1_ex2_rd
                   and (ex1_ex2_is_mem_read = '1'
                        or (ex1_ex2_io_read = '1'
                            and not g_in_forward_from_ex1_ex2)) then
                    match_a := true;
                end if;
                if ex2_mem_valid = '1' and ex2_mem_regwrite = '1'
                   and if_id_rsrc1 = ex2_mem_rd
                   and (ex2_mem_is_mem_read = '1' or ex2_mem_io_read = '1')
                   and ex2_mem_result_ready = '0' then
                    match_a := true;
                end if;
            end if;

            if if_id_use_b = '1' then
                if id_ex1_valid = '1' and id_ex1_regwrite = '1'
                   and if_id_rsrc2 = id_ex1_rd
                   and (id_ex1_is_mem_read = '1'
                        or (id_ex1_io_read = '1'
                            and not g_in_forward_from_ex1_ex2)) then
                    match_b := true;
                end if;
                if ex1_ex2_valid = '1' and ex1_ex2_regwrite = '1'
                   and if_id_rsrc2 = ex1_ex2_rd
                   and (ex1_ex2_is_mem_read = '1'
                        or (ex1_ex2_io_read = '1'
                            and not g_in_forward_from_ex1_ex2)) then
                    match_b := true;
                end if;
                if ex2_mem_valid = '1' and ex2_mem_regwrite = '1'
                   and if_id_rsrc2 = ex2_mem_rd
                   and (ex2_mem_is_mem_read = '1' or ex2_mem_io_read = '1')
                   and ex2_mem_result_ready = '0' then
                    match_b := true;
                end if;
            end if;
        end if;

        if match_a or match_b then
            raw_stall_int <= '1';
        end if;
    end process;

    process (if_id_valid, id_is_serializing, any_older_valid, older_serializing)
    begin
        serial_stall_int <= '0';
        if if_id_valid = '1' then
            if id_is_serializing = '1' and any_older_valid = '1' then
                serial_stall_int <= '1';
            elsif older_serializing = '1' then
                serial_stall_int <= '1';
            end if;
        end if;
    end process;

    id_ready <= '1' when raw_stall_int = '0' and serial_stall_int = '0'
                and global_hold = '0' and recovery_kills_id = '0' else '0';
    id_micro_fire_int <= '1' when if_id_valid = '1' and id_ready = '1'
                         and id_micro_ready = '1' else '0';
    id_consumes_int <= '1' when id_micro_fire_int = '1'
                       and (id_is_swap = '0' or swap_phase = '1') else '0';
    id_micro_fire <= id_micro_fire_int;
    id_consumes <= id_consumes_int;
    hazard_stall <= raw_stall_int or serial_stall_int;
    id_insert_bubble <= '1' when if_id_valid = '1'
                        and (raw_stall_int = '1' or serial_stall_int = '1')
                        and global_hold = '0' and recovery_kills_id = '0' else '0';

    can_advance_ifid <= not if_id_valid or id_consumes_int;
    if_id_advance <= '1' when can_advance_ifid = '1' and stop_if = '0'
                     and global_hold = '0' and recovery_kills_id = '0' else '0';
    id_ex1_advance <= not global_hold;
    ex1_ex2_advance <= not global_hold;
    ex2_mem_advance <= not global_hold;
    mem_wb_advance <= not global_hold;
end architecture rtl;