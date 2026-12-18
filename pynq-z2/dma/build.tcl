# Rebuilds the DMA loopback design from system_bd.tcl and makes system.xsa
# (bitstream included). Run from a folder holding system_bd.tcl and board_files/.
set boards [file normalize board_files]
create_project -force dma_build dma_build -part xc7z020clg400-1
set_property board_part_repo_paths [list $boards] [current_project]
set_property board_part [lindex [get_board_parts -filter {NAME =~ *pynq-z2*}] 0] [current_project]
if {[file exists stream_sum.sv]} {    ;# designs that use our own module
    import_files -norecurse {stream_sum.sv stream_sum_wrapper.v}
    update_compile_order -fileset sources_1
}
source system_bd.tcl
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
