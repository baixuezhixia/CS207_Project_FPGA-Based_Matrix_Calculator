set_property PACKAGE_PIN P17 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 10 -name clk [get_ports clk]


set_property -dict {PACKAGE_PIN R15 IOSTANDARD LVCMOS33 } [get_ports rst]

set_property -dict {PACKAGE_PIN R1 IOSTANDARD LVCMOS33} [get_ports func_sw[0]]
set_property -dict {PACKAGE_PIN N4 IOSTANDARD LVCMOS33} [get_ports func_sw[1]]

set_property -dict {PACKAGE_PIN R11 IOSTANDARD LVCMOS33 } [get_ports confirm_btn]

set_property -dict {PACKAGE_PIN M4 IOSTANDARD LVCMOS33 } [get_ports op_sw[0]]
set_property -dict {PACKAGE_PIN R2 IOSTANDARD LVCMOS33 } [get_ports op_sw[1]]
set_property -dict {PACKAGE_PIN P2 IOSTANDARD LVCMOS33 } [get_ports op_sw[2]]

set_property -dict {PACKAGE_PIN F6 IOSTANDARD LVCMOS33} [get_ports error_led]
set_property -dict {PACKAGE_PIN T4 IOSTANDARD LVCMOS33} [get_ports tx]
set_property -dict {PACKAGE_PIN N5 IOSTANDARD LVCMOS33} [get_ports rx]
set_property -dict {PACKAGE_PIN H4 IOSTANDARD LVCMOS33} [get_ports matrix_done_flag]
set_property -dict {PACKAGE_PIN J4 IOSTANDARD LVCMOS33} [get_ports input_flag]
set_property -dict {PACKAGE_PIN K1 IOSTANDARD LVCMOS33} [get_ports rx_matrix_w[2]]
set_property -dict {PACKAGE_PIN H6 IOSTANDARD LVCMOS33} [get_ports rx_matrix_w[1]]
set_property -dict {PACKAGE_PIN H5 IOSTANDARD LVCMOS33} [get_ports rx_matrix_w[0]]
set_property -dict {PACKAGE_PIN G4 IOSTANDARD LVCMOS33} [get_ports fifo_empty]
set_property -dict {PACKAGE_PIN J3 IOSTANDARD LVCMOS33} [get_ports where[3]]
set_property -dict {PACKAGE_PIN K6 IOSTANDARD LVCMOS33} [get_ports where[2]]
set_property -dict {PACKAGE_PIN L1 IOSTANDARD LVCMOS33} [get_ports where[1]]
set_property -dict {PACKAGE_PIN M1 IOSTANDARD LVCMOS33} [get_ports where[0]]
set_property -dict {PACKAGE_PIN K3 IOSTANDARD LVCMOS33} [get_ports zhenxiele]

set_property IOSTANDARD LVCMOS33 [get_ports seg_cs[*]] 
set_property PACKAGE_PIN G2 [get_ports seg_cs[0]] 
set_property PACKAGE_PIN C2 [get_ports seg_cs[1]] 
set_property PACKAGE_PIN C1 [get_ports seg_cs[2]] 
set_property PACKAGE_PIN H1 [get_ports seg_cs[3]] 
set_property PACKAGE_PIN G1 [get_ports seg_cs[4]] 
set_property PACKAGE_PIN F1 [get_ports seg_cs[5]] 
set_property PACKAGE_PIN E1 [get_ports seg_cs[6]] 
set_property PACKAGE_PIN G6 [get_ports seg_cs[7]] 

set_property -dict {PACKAGE_PIN B4 IOSTANDARD LVCMOS33} [get_ports seg_data[7]]
set_property -dict {PACKAGE_PIN A4 IOSTANDARD LVCMOS33} [get_ports seg_data[6]]
set_property -dict {PACKAGE_PIN A3 IOSTANDARD LVCMOS33} [get_ports seg_data[5]]
set_property -dict {PACKAGE_PIN B1 IOSTANDARD LVCMOS33} [get_ports seg_data[4]]
set_property -dict {PACKAGE_PIN A1 IOSTANDARD LVCMOS33} [get_ports seg_data[3]]
set_property -dict {PACKAGE_PIN B3 IOSTANDARD LVCMOS33} [get_ports seg_data[2]]
set_property -dict {PACKAGE_PIN B2 IOSTANDARD LVCMOS33} [get_ports seg_data[1]]
set_property -dict {PACKAGE_PIN D5 IOSTANDARD LVCMOS33} [get_ports seg_data[0]]


set_false_path -from [get_ports rst]