# ARM-only hardware: the Zynq processing system with the board preset
# (DDR, UART), exported as an .xsa for Vitis. No FPGA logic yet.
set_param board.repoPaths [list [file normalize board_files]]
create_project -force ps_hw ps_hw -part xc7z020clg400-1
set part [lindex [get_board_parts -filter {NAME =~ *pynq-z2*}] 0]
if {$part eq ""} { error "PYNQ-Z2 board files not found in board_files/" }
set_property board_part $part [current_project]

create_bd_design system
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 ps7]
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config {make_external "FIXED_IO, DDR" apply_board_preset "1"} $ps
set_property CONFIG.PCW_USE_M_AXI_GP0 0 $ps
validate_bd_design
save_bd_design

set bd [get_files system.bd]
generate_target all $bd
add_files -norecurse [make_wrapper -files $bd -top]
set_property top system_wrapper [current_fileset]
write_hw_platform -fixed -force system.xsa
puts "RESULT: wrote system.xsa for $part"
