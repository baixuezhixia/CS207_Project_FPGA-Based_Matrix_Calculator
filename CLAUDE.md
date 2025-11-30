# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a CS207 course project implementing an FPGA-based matrix calculator supporting matrix addition, subtraction, multiplication, and transposition operations. The project targets Xilinx Artix-7 FPGA (Basys3 board) with UART host communication.

## Essential Build Commands

```bash
# Development workflow - always start from scripts directory
cd scripts

# Simulation and testing
make sim          # Run system simulation
make sim-gui      # Run simulation with GTKWave viewer
make test         # Run test suite

# FPGA synthesis (Xilinx Vivado)
make synth        # Synthesize design
make impl         # Place and route
make bitstream    # Generate programming file
make program      # Program FPGA board

# Alternative: Intel Quartus synthesis
make quartus-synth

# Code quality
make lint         # Check Verilog syntax
make stats        # Show code statistics
make clean-all    # Clean all build files
```

## System Architecture

```
matrix_calculator_top.v (top module)
├── matrix_memory.v      # Dual-port BRAM for 3 matrices (A, B, Result)
├── matrix_controller.v  # FSM operation control and command parsing
├── matrix_arithmetic.v  # 32-bit fixed-point (16.16) arithmetic units
├── data_path.v         # Pipeline control and data routing
└── uart_interface.v    # 115200 baud serial communication
```

## Key Technical Specifications

- **Matrix Size**: Up to 32×32 matrices
- **Data Format**: 32-bit fixed-point (16.16 format)
- **Clock**: 100MHz (10ns period)
- **UART**: 115200 baud, 8-byte commands, 4-byte responses
- **Memory**: Dual-port block RAM, 3 matrices max
- **Target Device**: Xilinx Artix-7 xc7a35tcpg236-1

## Communication Protocol

### Command Format (8 bytes)
| Byte | Purpose |
|------|---------|
| 0    | Operation: 0x01=ADD, 0x02=SUB, 0x03=MUL, 0x04=TRANS |
| 1    | Matrix A dimensions (upper=rows, lower=cols) |
| 2-4  | Matrix dimensions |
| 5    | Data type (0x03=32-bit) |
| 6-7  | Reserved |

### Response Format (4 bytes)
| Byte | Purpose |
|------|---------|
| 0    | Status: 0x00=success, 0x01=error, 0x02=busy |
| 1-3  | Result metadata |

## Development Guidelines

### File Organization
- All Verilog source files are in `/src`
- Testbenches are in `/sim`
- Build outputs go to `/build`
- Constraints are in `/constraints`
- Always run make commands from `/scripts` directory

### Testing Strategy
- System-level testbench: `tb_matrix_calculator_top.v`
- Memory module testbench: `tb_matrix_memory.v`
- Use `make sim` for quick verification
- Use `make sim-gui` for detailed waveform analysis

### Code Standards
- Use meaningful module and signal names
- Include comments for complex logic
- Follow existing indentation patterns
- Test individual modules before integration

### Recent Development Notes
- Chinese comments were recently added to `matrix_calculator_top.v`
- Additional development work exists in `HumanMade_proj/` directory
- Recent commits show testing activity ("ceshi" means "test" in Chinese)

## Common Development Tasks

### Adding New Operations
1. Update command parser in `matrix_controller.v`
2. Add arithmetic logic in `matrix_arithmetic.v`
3. Update FSM states in controller
4. Add test cases to testbench
5. Update documentation

### Debugging Simulation Issues
1. Check VCD waveform file in `build/sim/`
2. Use GTKWave for visual debugging
3. Monitor status signals and state machines
4. Verify UART communication timing

### FPGA Implementation Issues
1. Check synthesis reports in `build/synth/`
2. Verify timing constraints in XDC file
3. Monitor resource utilization reports
4. Check for timing violations

## Critical Implementation Details

- Matrix operations use O(n²) to O(n³) cycles depending on operation
- Memory bandwidth is critical for performance
- Fixed-point arithmetic prevents floating-point complexity
- Pipeline design enables throughput optimization
- Dual-port memory allows simultaneous read/write operations