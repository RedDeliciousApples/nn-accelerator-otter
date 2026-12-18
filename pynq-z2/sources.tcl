# RTL file list, relative to the repository root (same set SIM.md simulates)
set dl 2022lab8.srcs/sources_1/imports/Downloads
set rtl {}
foreach f {ALU CSR_v1_05 control_unit_dcdr_v_1_07 control_unit_fsm_v_1_07 reg_file_v1_02
           dbounce_v1_02 one_shot_posneg_v1_03 otter_memory_v1_06 Exp6_OTTER_Wrapper_v1_02} {
    lappend rtl $dl/$f.sv
}
foreach f {reg_nb_v1_04 mux_8t1_nb_v1_03 mux_4t1_nb_v1_06 mux_2t1_nb_v1_04} { lappend rtl $dl/$f.v }
lappend rtl $dl/lab5/233lab5/233lab5.srcs/sources_1/new/OTTER_MCU.sv
foreach f {addr_gen accel_fsm accel_mmio dot_doer hidden_regs mac4 nn_accel} {
    lappend rtl 2022lab8.srcs/sources_1/new/$f.sv
}
lappend rtl pynq-z2/pynq_z2_top.sv
