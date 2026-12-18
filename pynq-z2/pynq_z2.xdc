# Pin locations from the PYNQ-Z2 board files (part0_pins.xml)
set_property -dict {PACKAGE_PIN H16 IOSTANDARD LVCMOS33} [get_ports sysclk]
create_clock -name sys_clk_pin -period 8.000 [get_ports sysclk]

set_property -dict {PACKAGE_PIN D19 IOSTANDARD LVCMOS33} [get_ports btn0]

set_property -dict {PACKAGE_PIN R14 IOSTANDARD LVCMOS33} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN P14 IOSTANDARD LVCMOS33} [get_ports {led[1]}]
set_property -dict {PACKAGE_PIN N16 IOSTANDARD LVCMOS33} [get_ports {led[2]}]
set_property -dict {PACKAGE_PIN M14 IOSTANDARD LVCMOS33} [get_ports {led[3]}]
set_property -dict {PACKAGE_PIN G17 IOSTANDARD LVCMOS33} [get_ports led4_g]

# OTTER clock: the wrapper divides the 100 MHz MMCM output by 2
create_generated_clock -name s_clk -source [get_pins mmcm/CLKOUT0] -divide_by 2 [get_pins otter/s_clk_reg/Q]
