# Run from the project root with: do sim/run_all_available.do
# Compile every current RTL unit once, in direct-instantiation dependency order,
# then run all current self-checking benches together in the master regression.
onerror {quit -f -code 1}

if {![file exists work]} {
    vlib work
}
vmap work work

set rtl_files [list \
    RTL/Common/isa_pkg.vhd \
    RTL/execution/alu.vhd \
    RTL/execution/alu_control.vhd \
    RTL/execution/forwarding_unit.vhd \
    RTL/execution/swap_temp.vhd \
    RTL/execution/effective_address.vhd \
    RTL/execution/branch_resolution.vhd \
    RTL/execution/ccr.vhd \
    RTL/predict/static_predictor.vhd \
    RTL/predict/dynamic_predictor.vhd \
    RTL/io/input_interface.vhd \
    RTL/io/output_interface.vhd \
    RTL/pipeline/enabled_register.vhd \
    RTL/pipeline/id_ex1_reg.vhd \
    RTL/pipeline/mem_wb_reg.vhd \
    RTL/pipeline/ex1_ex2_register.vhd \
    RTL/pipeline/ex2_mem_register.vhd \
    RTL/execution/ex1_stage.vhd \
    RTL/execution/ex2_stage.vhd \
    RTL/decode/opcode_decoder.vhd \
    RTL/decode/operand_selectors.vhd \
    RTL/decode/register_file.vhd \
    RTL/decode/swap_controller.vhd \
    RTL/decode/id_stage.vhd \
    RTL/wb/writeback.vhd \
    RTL/wb/wb_stage.vhd \
    RTL/memory/stack_control.vhd \
    RTL/memory/data_access_control.vhd \
    RTL/memory/frame_vector_path.vhd \
    RTL/memory/interrupt_controller.vhd \
    RTL/memory/mem_stage.vhd \
    RTL/control/recovery_select.vhd \
    RTL/control/halt_control.vhd \
    RTL/control/hazard_control.vhd]

foreach f $rtl_files {
    vcom -2002 -work work $f
}

set tb_files [list \
    tb/tb_alu_forward.vhd \
    tb/tb_ex2_branch.vhd \
    tb/tb_predictor.vhd \
    tb/tb_decode_rf.vhd \
    tb/tb_writeback_halt.vhd \
    tb/tb_member4_opt_b.vhd \
    tb/tb_in_ex1_to_mem.vhd \
    tb/tb_member2_3_4_regression.vhd]
foreach f $tb_files {
    vcom -2002 -work work $f
}

vsim -c work.tb_member2_3_4_regression
run 5000 ns
quit -sim

echo "Master regression time window completed. Review individual PASS/ALL CHECKS PASSED notes above."
quit -f
