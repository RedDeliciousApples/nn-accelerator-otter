# Starting point for the GUI step: the 2.3 design plus the engine sources.
set boards [file normalize board_files]
create_project engine_lab engine_lab -part xc7z020clg400-1
set_property board_part_repo_paths [list $boards] [current_project]
set_property board_part [lindex [get_board_parts -filter {NAME =~ *pynq-z2*}] 0] [current_project]
import_files -norecurse {stream_sum.sv stream_sum_wrapper.v matvec.sv matvec_wrapper.v}
update_compile_order -fileset sources_1
source system_bd.tcl
save_bd_design
set c [create_bd_cell -type module -reference matvec_wrapper probe]
puts "RESULT: interfaces [get_bd_intf_pins -of_objects $c]"
