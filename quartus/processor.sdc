# Provisional 50 MHz for integration. Confirm the period with the team.
create_clock -name CLK -period 20.000 [get_ports {CLK}]
derive_clock_uncertainty
