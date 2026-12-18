source pynq-z2/sources.tcl
set bin $::env(XILINX_VIVADO)/bin
exec $bin/xvlog.bat -sv {*}$rtl 2022lab8.srcs/sim_1/new/otter_nn_tb.sv pynq-z2/pynq_z2_tb.sv $::env(XILINX_VIVADO)/data/verilog/src/glbl.v >@ stdout
foreach tb {otter_nn_tb pynq_z2_tb} {
    exec $bin/xelab.bat -L unisims_ver $tb glbl -s ${tb}_sim >@ stdout
    exec $bin/xsim.bat ${tb}_sim -R >@ stdout
}
