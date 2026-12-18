# Non-project build. Run from a directory that holds a copy of the repo sources
# and otter_memory.mem (run.sh sets this up).
source pynq-z2/sources.tcl
read_verilog -sv $rtl
read_xdc pynq-z2/pynq_z2.xdc
synth_design -top pynq_z2_top -part xc7z020clg400-1
opt_design
place_design
phys_opt_design
route_design
report_utilization -file utilization.rpt
report_timing_summary -file timing.rpt
set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -hold]]
puts "RESULT: setup slack $wns ns, hold slack $whs ns"
if {$wns < 0 || $whs < 0} { error "timing not met" }
write_bitstream -force pynq_z2.bit
