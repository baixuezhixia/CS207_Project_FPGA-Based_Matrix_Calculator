# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a CS207 course project for developing an FPGA-Based Matrix Calculator. The project implements matrix operations on FPGA hardware using Verilog/VHDL.

## Project Architecture

Based on the documentation, the system consists of:

### Core Components
- **Matrix Memory Module**: Stores matrix data in block RAM
- **Matrix Operation Controller**: Coordinates matrix operations
- **Arithmetic Units**: Dedicated hardware for matrix calculations
- **Data Path Controller**: Manages data flow between components
- **Host Interface**: Communication interface for external systems

### Supported Operations
- Matrix addition and subtraction
- Matrix multiplication
- Matrix transposition
- Scalar operations

### Hardware Platform
- Target FPGA device (specific device to be determined from implementation files)
- External memory interface for large matrices
- Serial/UART interface for host communication

## Development Workflow

### Build Process
Since this is an FPGA project, the typical build flow would be:
1. **Synthesis**: Convert HDL code to netlist
2. **Implementation**: Place and route design on FPGA
3. **Bitstream Generation**: Create programming file
4. **Programming**: Load bitstream to FPGA

### Simulation and Testing
- HDL testbenches for individual modules
- System-level integration testing
- Host interface testing via serial communication

## File Structure Expectations

When the actual implementation files are present, expect:
```
/project_root
├── src/                    # HDL source files
│   ├── matrix_core.v      # Main matrix operation logic
│   ├── memory_controller.v # Memory management
│   ├── arithmetic_unit.v  # Calculation hardware
│   └── host_interface.v   # External communication
├── sim/                   # Simulation files
│   ├── tb_matrix_core.v   # Testbenches
│   └── test_vectors/      # Test data
├── constraints/           # FPGA constraint files
│   └── matrix_calc.xdc    # Pin assignments and timing
├── scripts/               # Build and automation scripts
└── docs/                  # Additional documentation
```

## Development Notes

1. **HDL Language**: Project uses Verilog/VHDL for hardware description
2. **Synthesis Tool**: Likely uses Xilinx Vivado or Intel Quartus
3. **Target Hardware**: FPGA development board with sufficient logic resources
4. **Matrix Size**: Configurable matrix dimensions based on available resources

## Key Technical Considerations

- **Resource Utilization**: Matrix operations require significant DSP slices and block RAM
- **Timing Constraints**: High-speed arithmetic operations need careful timing closure
- **Memory Bandwidth**: Matrix operations are memory-intensive
- **Scalability**: Design should support configurable matrix sizes

## Next Steps for Implementation

1. Set up FPGA development environment
2. Implement individual modules starting with memory controller
3. Create comprehensive testbenches
4. Integrate modules and verify system-level functionality
5. Optimize for performance and resource utilization