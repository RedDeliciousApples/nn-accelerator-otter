# Saves the GUI block design as a script. Run from the folder holding sum_lab/.
open_project sum_lab/sum_lab.xpr
open_bd_design [get_files system.bd]
validate_bd_design
write_bd_tcl -force system_bd.tcl
puts "RESULT: exported"
close_project
