# After run_all_available.do, run this file from the repo root in ModelSim GUI.
vsim -voptargs=+acc -lib build/regression/work tb_processor
foreach signal {clk reset intr pc sp flags in_port out_port} {
    add wave -radix hexadecimal sim:/tb_processor/$signal
}
for {set i 0} {$i < 8} {incr i} {
    add wave -label R$i -radix hexadecimal [format {sim:/tb_processor/regs(%d)} $i]
}
run 1200 ns
wave zoom full
