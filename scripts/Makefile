# Makefile for FPGA Matrix Calculator Project
# Supports both simulation and synthesis workflows

# Project parameters
PROJECT_NAME = matrix_calculator
TOP_MODULE = matrix_calculator_top
SIM_TOP = tb_$(TOP_MODULE)

# Directory structure
SRC_DIR = ../src
SIM_DIR = ../sim
CONSTRAINTS_DIR = ../constraints
BUILD_DIR = ../build
SYNTH_DIR = $(BUILD_DIR)/synth
SIM_BUILD_DIR = $(BUILD_DIR)/sim

# Source files
RTL_SOURCES = $(SRC_DIR)/matrix_memory.v \
              $(SRC_DIR)/matrix_controller.v \
              $(SRC_DIR)/matrix_arithmetic.v \
              $(SRC_DIR)/data_path.v \
              $(SRC_DIR)/uart_interface.v \
              $(SRC_DIR)/$(TOP_MODULE).v

SIM_SOURCES = $(SIM_DIR)/$(SIM_TOP).v \
              $(RTL_SOURCES)

# Constraint files
CONSTRAINTS = $(CONSTRAINTS_DIR)/matrix_calculator.xdc

# Tool paths (adjust for your installation)
IVERILOG = iverilog
VVP = vvp
GTKWAVE = gtkwave
VIVADO = vivado
QUARTUS = quartus

# Simulation parameters
SIM_TIMEOUT = 1000000
VCD_FILE = $(SIM_BUILD_DIR)/$(SIM_TOP).vcd

# Default target
.PHONY: all
all: help

.PHONY: help
help:
	@echo "FPGA Matrix Calculator Build System"
	@echo "=================================="
	@echo "Available targets:"
	@echo "  sim          - Run simulation"
	@echo "  sim-gui      - Run simulation with waveform viewer"
	@echo "  synth        - Synthesize for FPGA"
	@echo "  impl         - Implement (place and route)"
	@echo "  bitstream    - Generate bitstream"
	@echo "  clean        - Clean build files"
	@echo "  clean-all    - Clean all generated files"
	@echo ""
	@echo "Requirements:"
	@echo "  - Icarus Verilog (iverilog) for simulation"
	@echo "  - GTKWave for waveform viewing (optional)"
	@echo "  - Xilinx Vivado or Intel Quartus for synthesis"

# Create build directories
$(BUILD_DIR) $(SYNTH_DIR) $(SIM_BUILD_DIR):
	mkdir -p $@

# Simulation targets
.PHONY: sim
sim: $(SIM_BUILD_DIR) $(VCD_FILE)
	@echo "Running simulation..."
	$(VVP) -n $(SIM_BUILD_DIR)/$(SIM_TOP)
	@echo "Simulation completed. Check $(VCD_FILE) for waveforms."

.PHONY: sim-gui
sim-gui: sim
	@echo "Opening waveform viewer..."
	$(GTKWAVE) $(VCD_FILE) &

$(VCD_FILE): $(SIM_SOURCES) | $(SIM_BUILD_DIR)
	@echo "Compiling simulation..."
	$(IVERILOG) -o $(SIM_BUILD_DIR)/$(SIM_TOP) -s $(SIM_TOP) $(SIM_SOURCES)
	@echo "Simulation compiled successfully."

# Synthesis targets (Xilinx Vivado)
.PHONY: synth
synth: $(SYNTH_DIR)
	@echo "Starting synthesis with Vivado..."
	@echo "create_project $(PROJECT_NAME) $(SYNTH_DIR) -part xc7a35tcpg236-1" > $(SYNTH_DIR)/synth.tcl
	@echo "add_files {$(RTL_SOURCES)}" >> $(SYNTH_DIR)/synth.tcl
	@echo "add_files $(CONSTRAINTS)" >> $(SYNTH_DIR)/synth.tcl
	@echo "synth_design -top $(TOP_MODULE) -part xc7a35tcpg236-1" >> $(SYNTH_DIR)/synth.tcl
	@echo "report_utilization -file $(SYNTH_DIR)/utilization.rpt" >> $(SYNTH_DIR)/synth.tcl
	@echo "report_timing_summary -file $(SYNTH_DIR)/timing.rpt" >> $(SYNTH_DIR)/synth.tcl
	@echo "write_checkpoint -force $(SYNTH_DIR)/post_synth.dcp" >> $(SYNTH_DIR)/synth.tcl
	$(VIVADO) -mode batch -source $(SYNTH_DIR)/synth.tcl
	@echo "Synthesis completed. Check reports in $(SYNTH_DIR)"

.PHONY: impl
impl: synth
	@echo "Starting implementation..."
	@echo "open_checkpoint $(SYNTH_DIR)/post_synth.dcp" > $(SYNTH_DIR)/impl.tcl
	@echo "opt_design" >> $(SYNTH_DIR)/impl.tcl
	@echo "place_design" >> $(SYNTH_DIR)/impl.tcl
	@echo "route_design" >> $(SYNTH_DIR)/impl.tcl
	@echo "report_timing_summary -file $(SYNTH_DIR)/post_route_timing.rpt" >> $(SYNTH_DIR)/impl.tcl
	@echo "report_utilization -file $(SYNTH_DIR)/post_route_util.rpt" >> $(SYNTH_DIR)/impl.tcl
	@echo "write_checkpoint -force $(SYNTH_DIR)/post_route.dcp" >> $(SYNTH_DIR)/impl.tcl
	$(VIVADO) -mode batch -source $(SYNTH_DIR)/impl.tcl
	@echo "Implementation completed."

.PHONY: bitstream
bitstream: impl
	@echo "Generating bitstream..."
	@echo "open_checkpoint $(SYNTH_DIR)/post_route.dcp" > $(SYNTH_DIR)/bitstream.tcl
	@echo "write_bitstream -force $(SYNTH_DIR)/$(PROJECT_NAME).bit" >> $(SYNTH_DIR)/bitstream.tcl
	@echo "write_mem_info -force $(SYNTH_DIR)/$(PROJECT_NAME).mmi" >> $(SYNTH_DIR)/bitstream.tcl
	$(VIVADO) -mode batch -source $(SYNTH_DIR)/bitstream.tcl
	@echo "Bitstream generated: $(SYNTH_DIR)/$(PROJECT_NAME).bit"

# Intel Quartus targets (alternative)
.PHONY: quartus-synth
quartus-synth: $(SYNTH_DIR)
	@echo "Starting synthesis with Quartus..."
	@echo "PROJECT = $(PROJECT_NAME)" > $(SYNTH_DIR)/project.qpf
	@echo "FAMILY = \"Cyclone V\"" > $(SYNTH_DIR)/project.qsf
	@echo "DEVICE = 5CGXFC7C7F23C8" >> $(SYNTH_DIR)/project.qsf
	@echo "TOP_LEVEL_ENTITY = $(TOP_MODULE)" >> $(SYNTH_DIR)/project.qsf
	@for file in $(RTL_SOURCES); do echo "set_global_assignment -name VERILOG_FILE $$file" >> $(SYNTH_DIR)/project.qsf; done
	@echo "set_global_assignment -name SDC_FILE $(CONSTRAINTS)" >> $(SYNTH_DIR)/project.qsf
	$(QUARTUS) --flow compile $(SYNTH_DIR)/project.qpf

# Utility targets
.PHONY: lint
lint: $(RTL_SOURCES)
	@echo "Running Verilog lint check..."
	@iverilog -t null $(RTL_SOURCES) 2>&1 | grep -E "(error|warning)" || echo "No lint errors found."

.PHONY: format
format: $(RTL_SOURCES)
	@echo "Formatting Verilog files..."
	@for file in $(RTL_SOURCES); do \
		echo "Formatting $$file"; \
		# Add your formatting tool here, e.g., verible-format \
	done

.PHONY: docs
docs:
	@echo "Generating documentation..."
	@echo "Module List:" > $(BUILD_DIR)/docs.txt
	@for file in $(RTL_SOURCES); do \
		echo "" >> $(BUILD_DIR)/docs.txt; \
		echo "=== $$file ===" >> $(BUILD_DIR)/docs.txt; \
		grep -E "(module|input|output|parameter)" $$file >> $(BUILD_DIR)/docs.txt; \
	done
	@echo "Documentation generated in $(BUILD_DIR)/docs.txt"

.PHONY: stats
stats: $(RTL_SOURCES)
	@echo "Code Statistics:"
	@echo "================"
	@echo "Total lines: $$(wc -l $(RTL_SOURCES) | tail -1)"
	@echo "Module count: $$(grep -c '^module' $(RTL_SOURCES))"
	@echo "Input ports: $$(grep -c '^[[:space:]]*input' $(RTL_SOURCES))"
	@echo "Output ports: $$(grep -c '^[[:space:]]*output' $(RTL_SOURCES))"
	@echo "Parameters: $$(grep -c '^[[:space:]]*parameter' $(RTL_SOURCES))"

# Clean targets
.PHONY: clean
clean:
	@echo "Cleaning simulation files..."
	rm -rf $(SIM_BUILD_DIR)
	@echo "Cleaning synthesis files..."
	rm -rf $(SYNTH_DIR)/*.log $(SYNTH_DIR)/*.jou

.PHONY: clean-all
clean-all:
	@echo "Cleaning all build files..."
	rm -rf $(BUILD_DIR)
	@echo "All build files cleaned."

# Programming targets (hardware-specific)
.PHONY: program
program: bitstream
	@echo "Programming FPGA..."
	@echo "Use Vivado Hardware Manager or Quartus Programmer"
	@echo "Target bitstream: $(SYNTH_DIR)/$(PROJECT_NAME).bit"

.PHONY: program-flash
program-flash: bitstream
	@echo "Programming flash memory..."
	@echo "Use appropriate programming tool for your board"

# Test targets
.PHONY: test
test: sim
	@echo "Running automated tests..."
	@echo "Check simulation results for PASS/FAIL status"

.PHONY: test-all
test-all:
	@echo "Running comprehensive test suite..."
	$(MAKE) clean
	$(MAKE) test
	$(MAKE) lint
	$(MAKE) stats
	@echo "All tests completed."

# Development workflow
.PHONY: dev
dev:
	@echo "Development workflow:"
	@echo "1. Edit source files in $(SRC_DIR)"
	@echo "2. Run 'make lint' to check syntax"
	@echo "3. Run 'make sim' to test functionality"
	@echo "4. Run 'make synth' to check synthesis"
	@echo "5. Run 'make impl' for place and route"
	@echo "6. Run 'make bitstream' for final bitstream"

.PHONY: install-deps
install-deps:
	@echo "Installing dependencies..."
	@echo "For Ubuntu/Debian:"
	@echo "  sudo apt-get install iverilog gtkwave"
	@echo "For synthesis:"
	@echo "  - Xilinx Vivado (download from xilinx.com)"
	@echo "  - Intel Quartus (download from intel.com)"

# Include dependency tracking
-include $(SIM_BUILD_DIR)/*.d

$(SIM_BUILD_DIR)/%.d: $(SIM_DIR)/%.v | $(SIM_BUILD_DIR)
	@echo "Generating dependencies for $*.v..."
	$(IVERILOG) -M $(SIM_BUILD_DIR)/$*.d -o /dev/null $*.v 2>/dev/null || true

# Help for specific tools
.PHONY: help-vivado
help-vivado:
	@echo "Vivado-specific commands:"
	@echo "  make synth      - Run synthesis"
	@echo "  make impl       - Run implementation"
	@echo "  make bitstream  - Generate bitstream"
	@echo "  make program    - Program FPGA"

.PHONY: help-quartus
help-quartus:
	@echo "Quartus-specific commands:"
	@echo "  make quartus-synth  - Run Quartus synthesis"
	@echo "  Check Quartus GUI for implementation and programming"

.PHONY: help-sim
help-sim:
	@echo "Simulation commands:"
	@echo "  make sim        - Run simulation"
	@echo "  make sim-gui    - Run with waveform viewer"
	@echo "  make test       - Run test suite"

# Version info
.PHONY: version
version:
	@echo "Matrix Calculator Build System v1.0"
	@echo "Target FPGA: Xilinx Artix-7 / Intel Cyclone V"
	@echo "Clock: 100MHz"
	@echo "UART: 115200 baud"

# Default rule for unknown targets
%:
	@echo "Unknown target: $@"
	@echo "Run 'make help' for available targets"

# Prevent make from trying to remake this Makefile
Makefile: ;

# Export variables for sub-makes
export SRC_DIR SIM_DIR CONSTRAINTS_DIR BUILD_DIR SYNTH_DIR SIM_BUILD_DIR
export RTL_SOURCES SIM_SOURCES CONSTRAINTS
export IVERILOG VVP GTKWAVE VIVADO QUARTUS