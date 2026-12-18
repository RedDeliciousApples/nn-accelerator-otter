# Quick check of the engine alone: does it make 100 MHz, and what does it use?
read_verilog -sv matvec.sv
synth_design -top matvec -part xc7z020clg400-1 -mode out_of_context
create_clock -period 10.000 [get_ports aclk]
opt_design
place_design
route_design
report_utilization -file utilization.rpt
report_timing -max_paths 1 -file worst_path.rpt
puts "RESULT: setup slack [get_property SLACK [get_timing_paths -max_paths 1 -setup]] ns"
