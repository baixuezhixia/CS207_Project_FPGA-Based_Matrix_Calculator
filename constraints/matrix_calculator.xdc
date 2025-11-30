# FPGA Constraints for Matrix Calculator
# Target: Xilinx Artix-7 (Basys3 board) - adjust for your specific FPGA

# Clock constraint - 100MHz
set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

# Reset button
set_property PACKAGE_PIN R2 [get_ports reset]
set_property IOSTANDARD LVCMOS33 [get_ports reset]

# UART interface
set_property PACKAGE_PIN A18 [get_ports uart_rx]
set_property IOSTANDARD LVCMOS33 [get_ports uart_rx]

set_property PACKAGE_PIN B18 [get_ports uart_tx]
set_property IOSTANDARD LVCMOS33 [get_ports uart_tx]

# Status LEDs
set_property PACKAGE_PIN U16 [get_ports {status_leds[0]}]
set_property PACKAGE_PIN E19 [get_ports {status_leds[1]}]
set_property PACKAGE_PIN U19 [get_ports {status_leds[2]}]
set_property PACKAGE_PIN V19 [get_ports {status_leds[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {status_leds[*]}]

set_property PACKAGE_PIN H17 [get_ports operation_done_led]
set_property IOSTANDARD LVCMOS33 [get_ports operation_done_led]

set_property PACKAGE_PIN K15 [get_ports error_led]
set_property IOSTANDARD LVCMOS33 [get_ports error_led]

# Debug outputs (if connected to pins)
# set_property PACKAGE_PIN T15 [get_ports {debug_state[0]}]
# set_property PACKAGE_PIN T14 [get_ports {debug_state[1]}]
# set_property PACKAGE_PIN K16 [get_ports {debug_state[2]}]
# set_property PACKAGE_PIN J16 [get_ports {debug_state[3]}]
# set_property IOSTANDARD LVCMOS33 [get_ports {debug_state[*]}]

# Timing constraints for UART
set_input_delay -clock sys_clk_pin -min -0.5 [get_ports uart_rx]
set_input_delay -clock sys_clk_pin -max 0.5 [get_ports uart_rx]
set_output_delay -clock sys_clk_pin -min -0.5 [get_ports uart_tx]
set_output_delay -clock sys_clk_pin -max 0.5 [get_ports uart_tx]

# Multi-cycle constraints for memory operations
set_multicycle_path 2 -setup -from [get_cells matrix_controller_inst] -to [get_cells memory_inst]
set_multicycle_path 1 -hold -from [get_cells matrix_controller_inst] -to [get_cells memory_inst]

# False paths for asynchronous reset
set_false_path -from [get_ports reset] -to [all_registers]

# Clock domain crossing constraints (if any)
# set_clock_groups -name async_clocks -asynchronous -group [get_clocks sys_clk_pin]

# Resource utilization goals
# set_property MAX_FANOUT 16 [get_designs matrix_calculator_top]
# set_property MAX_DELAY 5 [get_designs matrix_calculator_top]

# Block RAM configuration
# set_property RAM_STYLE block [get_cells memory_inst/memory_array]

# DSP slice usage
# set_property USE_DSP48 YES [get_cells arithmetic_inst/*mult*]

# Implementation strategy
# set_property strategy Performance_Explore [get_runs impl_1]
# set_property steps.opt_design.args.directive Explore [get_runs impl_1]
# set_property steps.place_design.args.directive Explore [get_runs impl_1]
# set_property steps.route_design.args.directive Explore [get_runs impl_1]