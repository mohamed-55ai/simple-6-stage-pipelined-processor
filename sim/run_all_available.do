# Run from the repository root. The Quartus project owns RTL compile order.
onerror {quit -f -code 1}
onbreak {quit -f -code 1}
set BreakOnAssertion 2
file mkdir regression
set lib work
if {![file exists $lib]} {vlib $lib}
set manifest [open quartus/processor.qsf r]
set rtl_files {}
while {[gets $manifest line] >= 0} {
    if {[regexp {^set_global_assignment -name VHDL_FILE \.\./(.*)$} $line -> path]} {
        lappend rtl_files $path
    }
}
close $manifest
vcom -93 -work $lib {*}$rtl_files
set tb_files [list \
    tb/tb_alu_forward.vhd \
    tb/tb_ex1_operand_share.vhd \
    tb/tb_pipeline_idex_data_enable.vhd \
    tb/tb_swap_reuse.vhd \
    tb/tb_ex2_branch.vhd \
    tb/tb_predictor.vhd \
    tb/tb_decode_rf.vhd \
    tb/tb_writeback_halt.vhd \
    tb/tb_member4_opt_b.vhd \
    tb/tb_in_ex1_to_mem.vhd \
    tb/tb_member2_3_4_regression.vhd]
set tb_files [concat $tb_files [list tb/tb_stack_control_area.vhd]]
vcom -2008 -work $lib {*}$tb_files tb/tb_ram_tracker.vhd tb/tb_fetch.vhd tb/tb_processor.vhd tb/tb_logic_program.vhd tb/tb_alu_equivalence.vhd tb/tb_register_file.vhd tb/tb_irq_pc.vhd
foreach bench {tb_ram_tracker tb_fetch tb_member2_3_4_regression tb_processor tb_logic_program tb_alu_equivalence tb_register_file tb_irq_pc tb_stack_control_area tb_ex1_operand_share tb_pipeline_idex_data_enable tb_swap_reuse} {
    vsim -wlf regression/$bench.wlf -lib $lib $bench
    if {$bench eq "tb_member2_3_4_regression"} {run 10 us} else {run -all}
    quit -sim
}
quit -f -code 0
