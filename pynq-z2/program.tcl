# Loads the bitstream over JTAG. Volatile: a power cycle clears it.
open_hw_manager
connect_hw_server
open_hw_target
set dev [get_hw_devices xc7z020_1]
set_property PROGRAM.FILE pynq_z2.bit $dev
program_hw_devices $dev
puts "RESULT: DONE pin = [get_property REGISTER.IR.BIT5_DONE $dev]"
close_hw_target
disconnect_hw_server
