# Run from repository root with vsim -c -do "do sim/member1.do"
onerror {quit -code 1}
onbreak {quit -code 1}
set BreakOnAssertion 2
file mkdir build/member1
set lib build/member1/work
if {![file exists $lib]} {vlib $lib}
vcom -93 -work $lib RTL/Common/isa_pkg.vhd RTL/memory/unified_ram.vhd RTL/memory/memory_controller.vhd RTL/if/pc_controller.vhd RTL/if/fetch_unit.vhd RTL/pipeline/if_id_register.vhd
vcom -2008 -work $lib tb/tb_ram_tracker.vhd tb/tb_fetch.vhd
foreach bench {tb_ram_tracker tb_fetch} {
    vsim -wlf build/member1/$bench.wlf -voptargs=+acc -lib $lib $bench
    log -r /*
    run -all
    quit -sim
}
quit -code 0
