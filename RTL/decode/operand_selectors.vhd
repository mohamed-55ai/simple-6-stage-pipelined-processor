library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

-- Selects the registers an instruction actually names.  The SAME selected
-- ids go to the register file, the HDU and the Forward Unit (via ID/EX1).
entity operand_selectors is
    port (
        instruction      : in  word_t;      -- IF/ID.W1
        Use_Rdst_As_Src1 : in  std_logic;   -- A : 0=F2, 1=F1
        B_Select         : in  b_sel_t;     -- B : 0=F2, 1=F3 (diagram)
        Is_Swap          : in  std_logic;
        Swap_Phase       : in  std_logic;
        Is_Use_Rs        : in  std_logic;
        Is_Use_Rt        : in  std_logic;

        Rsrc1            : out reg_id_t;
        Rsrc2            : out reg_id_t;
        Rdst             : out reg_id_t;
        Uses_Rsrc1       : out std_logic;
        Uses_Rsrc2       : out std_logic
    );
end entity operand_selectors;

architecture rtl of operand_selectors is
    signal f1, f2, f3 : reg_id_t;
begin
    f1 <= get_reg_field_26_24(instruction);
    f2 <= get_reg_field_23_21(instruction);
    f3 <= get_reg_field_20_18(instruction);

    Rsrc1 <= f1 when Use_Rdst_As_Src1 = A_SEL_F1 else f2;

    with B_Select select
        Rsrc2 <= f3 when B_SEL_F3,
                 f2 when others;

    -- Only SWAP phase 1 writes the F2 register.
    Rdst <= f2 when (Is_Swap = '1' and Swap_Phase = SWAP_PHASE_1) else f1;

    Uses_Rsrc1 <= Is_Use_Rs;
    Uses_Rsrc2 <= Is_Use_Rt;
end architecture rtl;