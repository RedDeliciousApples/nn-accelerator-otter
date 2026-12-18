# Initializes the ARM over JTAG and starts the program (xsdb). Volatile.
connect
targets -set -filter {name =~ "APU*"}
rst -system
after 2000
if {[file exists system.bit]} { fpga -file system.bit }
set init [lindex [glob -nocomplain ws/plat/hw/ps7_init.tcl ws/plat/export/plat/hw/ps7_init.tcl ws/plat/hw/sdt/ps7_init.tcl] 0]
if {$init eq ""} { error "ps7_init.tcl not found" }
source $init
ps7_init
ps7_post_config
targets -set -filter {name =~ "*A9*#0"}
rst -processor
dow ws/app/build/app.elf
if {[file exists load.tcl]} { source load.tcl }    ;# extra data for DDR
con
puts "RESULT: program started"
