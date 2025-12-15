set_property PACKAGE_PIN P17 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 10 -name clk [get_ports clk]


set_property -dict {PACKAGE_PIN R15 IOSTANDARD LVCMOS33 } [get_ports rst]

set_property -dict {PACKAGE_PIN R1 IOSTANDARD LVCMOS33} [get_ports func_sw[0]]
set_property -dict {PACKAGE_PIN N4 IOSTANDARD LVCMOS33} [get_ports func_sw[1]]

set_property -dict {PACKAGE_PIN R11 IOSTANDARD LVCMOS33 } [get_ports confirm_btn]
set_property -dict {PACKAGE_PIN V1 IOSTANDARD LVCMOS33 } [get_ports step_btn]
set_property -dict {PACKAGE_PIN T5 IOSTANDARD LVCMOS33 } [get_ports rand_sel_on]

set_property -dict {PACKAGE_PIN M4 IOSTANDARD LVCMOS33 } [get_ports op_sw[0]]
set_property -dict {PACKAGE_PIN R2 IOSTANDARD LVCMOS33 } [get_ports op_sw[1]]
set_property -dict {PACKAGE_PIN P2 IOSTANDARD LVCMOS33 } [get_ports op_sw[2]]

set_property -dict {PACKAGE_PIN F6 IOSTANDARD LVCMOS33} [get_ports error_led]
set_property -dict {PACKAGE_PIN T4 IOSTANDARD LVCMOS33} [get_ports tx]
set_property -dict {PACKAGE_PIN N5 IOSTANDARD LVCMOS33} [get_ports rx]
set_property -dict {PACKAGE_PIN P4 IOSTANDARD LVCMOS33} [get_ports matrix_num[1]]
set_property -dict {PACKAGE_PIN P3 IOSTANDARD LVCMOS33} [get_ports matrix_num[0]]
set_property -dict {PACKAGE_PIN P5 IOSTANDARD LVCMOS33} [get_ports clear_data]

set_property IOSTANDARD LVCMOS33 [get_ports seg_cs[*]] 
set_property PACKAGE_PIN G2 [get_ports seg_cs[0]] 
set_property PACKAGE_PIN C2 [get_ports seg_cs[1]] 
set_property PACKAGE_PIN C1 [get_ports seg_cs[2]] 
set_property PACKAGE_PIN H1 [get_ports seg_cs[3]] 
set_property PACKAGE_PIN G1 [get_ports seg_cs[4]] 
set_property PACKAGE_PIN F1 [get_ports seg_cs[5]] 
set_property PACKAGE_PIN E1 [get_ports seg_cs[6]] 
set_property PACKAGE_PIN G6 [get_ports seg_cs[7]] 

set_property -dict {PACKAGE_PIN B4 IOSTANDARD LVCMOS33} [get_ports seg_data0[7]]
set_property -dict {PACKAGE_PIN A4 IOSTANDARD LVCMOS33} [get_ports seg_data0[6]]
set_property -dict {PACKAGE_PIN A3 IOSTANDARD LVCMOS33} [get_ports seg_data0[5]]
set_property -dict {PACKAGE_PIN B1 IOSTANDARD LVCMOS33} [get_ports seg_data0[4]]
set_property -dict {PACKAGE_PIN A1 IOSTANDARD LVCMOS33} [get_ports seg_data0[3]]
set_property -dict {PACKAGE_PIN B3 IOSTANDARD LVCMOS33} [get_ports seg_data0[2]]
set_property -dict {PACKAGE_PIN B2 IOSTANDARD LVCMOS33} [get_ports seg_data0[1]]
set_property -dict {PACKAGE_PIN D5 IOSTANDARD LVCMOS33} [get_ports seg_data0[0]]


set_property -dict {PACKAGE_PIN D4 IOSTANDARD LVCMOS33} [get_ports seg_data1[7]]
set_property -dict {PACKAGE_PIN E3 IOSTANDARD LVCMOS33} [get_ports seg_data1[6]]
set_property -dict {PACKAGE_PIN D3 IOSTANDARD LVCMOS33} [get_ports seg_data1[5]]
set_property -dict {PACKAGE_PIN F4 IOSTANDARD LVCMOS33} [get_ports seg_data1[4]]
set_property -dict {PACKAGE_PIN F3 IOSTANDARD LVCMOS33} [get_ports seg_data1[3]]
set_property -dict {PACKAGE_PIN E2 IOSTANDARD LVCMOS33} [get_ports seg_data1[2]]
set_property -dict {PACKAGE_PIN D2 IOSTANDARD LVCMOS33} [get_ports seg_data1[1]]
set_property -dict {PACKAGE_PIN H2 IOSTANDARD LVCMOS33} [get_ports seg_data1[0]]


set_property -dict {PACKAGE_PIN U3 IOSTANDARD LVCMOS33} [get_ports {cd_sw[3]}]
set_property -dict {PACKAGE_PIN U2 IOSTANDARD LVCMOS33} [get_ports {cd_sw[2]}]
set_property -dict {PACKAGE_PIN V2 IOSTANDARD LVCMOS33} [get_ports {cd_sw[1]}]
set_property -dict {PACKAGE_PIN V5 IOSTANDARD LVCMOS33} [get_ports {cd_sw[0]}]

set_false_path -from [get_ports rst]