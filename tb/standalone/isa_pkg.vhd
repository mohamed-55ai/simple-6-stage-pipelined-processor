-- Standalone contract only. Replace this compilation unit with Member 2's package.
library ieee;
use ieee.std_logic_1164.all;

package isa_pkg is
  subtype word_t is std_logic_vector(31 downto 0);
  subtype addr_t is std_logic_vector(11 downto 0);
  subtype opcode_t is std_logic_vector(4 downto 0);
  type memory_owner_t is (FETCH, DATA, BOOT, INT);
  type if_id_t is record
    w1, w2 : word_t;
    pc, seq_pc, pred_pc : addr_t;
    pred_taken, pred_valid, valid : std_logic;
  end record;
  function has_w2(op : opcode_t) return boolean;
end package;

package body isa_pkg is
  function has_w2(op : opcode_t) return boolean is
  begin
    case op is
      when "01100" | "01110" | "01111" | "10010" | "10011" | "10100" |
           "10101" | "10110" | "10111" | "11000" | "11001" => return true;
      when others => return false;
    end case;
  end;
end package body;
