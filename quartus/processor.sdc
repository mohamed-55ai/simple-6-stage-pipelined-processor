# 50 MHz processor clock
create_clock -name CLK -period 20.000 [get_ports {CLK}]
derive_clock_uncertainty
