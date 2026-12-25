# Run from repository root with vsim -c -do "do sim/fetch.do"
onerror {quit -code 1}
onbreak {quit -code 1}
set BreakOnAssertion 2
file mkdir build/fetch
set lib build/fetch/work
if {![file exists $lib]} {vlib $lib}
vcom -93 -work $lib RTL/Common/isa_pkg.vhd RTL/memory/unified_ram.vhd RTL/memory/memory_controller.vhd RTL/if/fetch_stage.vhd RTL/pipeline/pipeline_registers.vhd
vcom -2008 -work $lib tb/tb_ram_tracker.vhd tb/tb_fetch.vhd
foreach bench {tb_ram_tracker tb_fetch} {
    vsim -wlf build/fetch/$bench.wlf -voptargs=+acc -lib $lib $bench
    log -r /*
    run -all
    quit -sim
}
quit -code 0
