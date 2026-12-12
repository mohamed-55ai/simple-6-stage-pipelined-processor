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