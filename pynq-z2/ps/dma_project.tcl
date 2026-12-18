# Starting point for stage 2.2, to be finished by hand in the Vivado GUI:
# a project holding only the preset processing system.
set part [lindex [get_board_parts -quiet -filter {NAME =~ *pynq-z2*}] 0]
set boards [file normalize board_files]
create_project dma_lab dma_lab -part xc7z020clg400-1
set_property board_part_repo_paths [list $boards] [current_project]
set part [lindex [get_board_parts -filter {NAME =~ *pynq-z2*}] 0]
set_property board_part $part [current_project]
create_bd_design system
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 ps7]
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config {make_external "FIXED_IO, DDR" apply_board_preset "1"} $ps
save_bd_design
puts "RESULT: FCLK0 = [get_property CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ $ps] MHz,\
 GP0 = [get_property CONFIG.PCW_USE_M_AXI_GP0 $ps], HP0 = [get_property CONFIG.PCW_USE_S_AXI_HP0 $ps]"
