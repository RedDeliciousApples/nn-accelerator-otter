# Rebuilds the DMA loopback design from system_bd.tcl and makes system.xsa
# (bitstream included). Run from a folder holding system_bd.tcl and board_files/.
set boards [file normalize board_files]
create_project -force dma_build dma_build -part xc7z020clg400-1
set_property board_part_repo_paths [list $boards] [current_project]
set_property board_part [lindex [get_board_parts -filter {NAME =~ *pynq-z2*}] 0] [current_project]
set own [concat [glob -nocomplain *.sv] [glob -nocomplain *.v]]
if {[llength $own]} {    ;# designs that use our own modules
    import_files -norecurse $own
    update_compile_order -fileset sources_1
}
source system_bd.tcl
if {[file exists fclk_mhz.txt]} {    ;# optional: try another FPGA clock
    set f [open fclk_mhz.txt]; set mhz [string trim [read $f]]; close $f
    set_property CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ $mhz [get_bd_cells ps7]
    puts "RESULT: asked for $mhz MHz, got [get_property CONFIG.PCW_ACT_FPGA0_PERIPHERAL_FREQMHZ [get_bd_cells ps7]] MHz"
    save_bd_design
}
validate_bd_design
set bd [get_files system.bd]
generate_target all $bd
add_files -norecurse [make_wrapper -files $bd -top]
set_property top system_wrapper [current_fileset]
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} { error "build failed" }
open_run impl_1
report_utilization -file utilization.rpt
report_timing_summary -file timing.rpt
set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -hold]]
puts "RESULT: setup slack $wns ns, hold slack $whs ns"
if {$wns < 0 || $whs < 0} { error "timing not met" }
write_hw_platform -fixed -include_bit -force system.xsa
puts "RESULT: wrote system.xsa"
