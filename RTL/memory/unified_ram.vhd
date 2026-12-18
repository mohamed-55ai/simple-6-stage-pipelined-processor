library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use ieee.std_logic_textio.all;
use work.isa_pkg.all;

entity unified_ram is
  generic (SIM_HEX : string := ""; INIT_MIF : string);
  port (
    clk, ram_en, ram_we : in std_logic;
    address : in addr_t;
    writeData : in word_t;
    readData : out word_t
  );
end entity;

architecture rtl of unified_ram is
  type ram_t is array (0 to 4095) of word_t;
  -- synthesis translate_off
  impure function load_image return ram_t is
    file image : text;
    variable row : line;
    variable mem : ram_t := (others => (others => '0'));
  begin
    if SIM_HEX /= "" then
      file_open(image, SIM_HEX, read_mode);
      for i in mem'range loop
        assert not endfile(image) report "Short RAM image" severity failure;
        readline(image, row);
        hread(row, mem(i));
      end loop;
      assert endfile(image) report "Oversized RAM image" severity failure;
      file_close(image);
    end if;
    return mem;
  end function;
  -- synthesis translate_on
  signal ram : ram_t
    -- synthesis translate_off
    := load_image
    -- synthesis translate_on
    ;
  attribute ramstyle : string;
  attribute ramstyle of ram : signal is "M10K";
  attribute ram_init_file : string;
  attribute ram_init_file of ram : signal is INIT_MIF;
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if ram_en = '1' then
        if ram_we = '1' then
          ram(to_integer(unsigned(address))) <= writeData;
        else
          readData <= ram(to_integer(unsigned(address)));
        end if;
      end if;
    end if;
  end process;
end architecture;
