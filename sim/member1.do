# Run from repository root with vsim -c -do "do sim/member1.do"
onerror {quit -code 1}
onbreak {quit -code 1}
set BreakOnAssertion 2
file mkdir build/member1
set lib build/member1/work
if {![file exists $lib]} {vlib $lib}
set pkg src/common/isa_pkg.vhd
if {![file exists $pkg]} {set pkg tb/standalone/isa_pkg.vhd}
foreach src [list $pkg src/memory/unified_ram.vhd src/memory/memory_controller.vhd src/if/pc_controller.vhd src/if/fetch_unit.vhd src/pipeline/if_id_register.vhd tb/tb_ram_tracker.vhd tb/tb_fetch.vhd] {
    vcom -2008 -work $lib $src
}
foreach bench {tb_ram_tracker tb_fetch} {
    vsim -wlf build/member1/$bench.wlf -voptargs=+acc -lib $lib $bench
    log -r /*
    run -all
    quit -sim
}
quit -code 0
