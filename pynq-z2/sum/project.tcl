# Starting point for the GUI step: the 2.2 design plus the module sources.
set boards [file normalize board_files]
create_project sum_lab sum_lab -part xc7z020clg400-1
set_property board_part_repo_paths [list $boards] [current_project]
set_property board_part [lindex [get_board_parts -filter {NAME =~ *pynq-z2*}] 0] [current_project]
import_files -norecurse {stream_sum.sv stream_sum_wrapper.v}
update_compile_order -fileset sources_1
source system_bd.tcl
save_bd_design
# check the module can be placed, then take it out again without saving
set c [create_bd_cell -type module -reference stream_sum_wrapper probe]
puts "RESULT: interfaces [get_bd_intf_pins -of_objects $c]"
