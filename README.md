# FPGA-Based Matrix Calculator jinitaimei
A hardware-accelerated matrix calculator implemented on FPGA, supporting matrix addition, subtraction, multiplication, and transposition operations.

## Features

- **Matrix Operations**: Addition, Subtraction, Multiplication, Transposition
- **Hardware Acceleration**: Dedicated arithmetic units for high-performance matrix operations
- **UART Interface**: 115200 baud serial communication for host control
- **Configurable Matrix Size**: Supports matrices up to 32x32
- **Fixed-Point Arithmetic**: 32-bit fixed-point (16.16 format) for predictable hardware behavior
- **Dual-Port Memory**: Efficient memory access with dual-port block RAM
- **Pipeline Architecture**: Optimized for throughput with multi-stage pipeline

## Architecture
#?
### System Overview
```
┌─────────────────────────────────────────────────────────────┐
│                    Matrix Calculator Top                    │
├─────────────────────────────────────────────────────────────┤
│  UART Interface    │  Matrix Controller │  Data Path       │
│  (115200 baud)     │  (FSM Control)     │  (Pipeline)      │
├─────────────────────────────────────────────────────────────┤
│  Matrix Memory     │  Arithmetic Units  │  Status/Debug    │
│  (Dual-Port RAM)   │  (Fixed-Point)     │  (LEDs/Signals)  │
└─────────────────────────────────────────────────────────────┘
```

### Core Modules

1. **Matrix Memory Module** (`matrix_memory.v`)
   - Dual-port block RAM interface
   - Stores up to 3 matrices (A, B, Result)
   - Configurable address mapping

2. **Matrix Controller** (`matrix_controller.v`)
   - FSM-based operation control
   - Input validation and error handling
   - Coordinates data flow between modules

3. **Arithmetic Units** (`matrix_arithmetic.v`)
   - 32-bit fixed-point operations
   - Addition, subtraction, multiplication
   - Overflow/underflow detection

4. **Data Path Controller** (`data_path.v`)
   - Manages data routing and pipeline
   - Address generation and alignment
   - Performance monitoring

5. **UART Interface** (`uart_interface.v`)
   - 115200 baud serial communication
   - Command parsing and response formatting
   - FIFO buffers for data streaming

6. **Top-Level Integration** (`matrix_calculator_top.v`)
   - Module interconnection
   - System control FSM
   - Status and debug outputs

## API Protocol

### Command Format (8 bytes)
| Byte | Description |
|------|-------------|
| 0    | Operation Code (0x01=ADD, 0x02=SUB, 0x03=MUL, 0x04=TRANS) |
| 1    | Matrix A Rows (upper nibble=rows, lower nibble=columns) |
| 2    | Matrix A Columns |
| 3    | Matrix B Rows |
| 4    | Matrix B Columns |
| 5    | Data Type (0x01=8-bit, 0x02=16-bit, 0x03=32-bit) |
| 6    | Reserved |
| 7    | Reserved |

### Response Format (4 bytes)
| Byte | Description |
|------|-------------|
| 0    | Status (0x00=success, 0x01=error, 0x02=busy) |
| 1-3  | Result metadata |

## File Structure

```
matrix_calculator/
├── src/                    # HDL source files
│   ├── matrix_memory.v    # Memory module
│   ├── matrix_controller.v # Operation controller
│   ├── matrix_arithmetic.v # Arithmetic units
│   ├── data_path.v        # Data path controller
│   ├── uart_interface.v   # UART communication
│   └── matrix_calculator_top.v # Top-level integration
├── sim/                   # Simulation files
│   ├── tb_matrix_memory.v
│   ├── tb_matrix_calculator_top.v
│   └── ...
├── constraints/           # FPGA constraint files
│   └── matrix_calculator.xdc
├── scripts/               # Build scripts
│   └── Makefile
├── build/                 # Build output (generated)
└── docs/                  # Documentation
```

## Building and Running

### Prerequisites
- **Simulation**: Icarus Verilog, GTKWave (optional)
- **Synthesis**: Xilinx Vivado or Intel Quartus
- **FPGA Board**: Artix-7, Cyclone V, or similar

### Quick Start

1. **Clone the repository**
   ```bash
   cd matrix_calculator
   ```

2. **Run simulation**
   ```bash
   cd scripts
   make sim
   ```

3. **Synthesize for FPGA**
   ```bash
   make synth
   make impl
   make bitstream
   ```

4. **Program FPGA**
   ```bash
   make program
   ```

### Detailed Build Instructions

#### Simulation
```bash
cd scripts
make sim          # Run simulation
make sim-gui      # Run with waveform viewer
make test         # Run test suite
```

#### Synthesis (Xilinx Vivado)
```bash
make synth        # Run synthesis
make impl         # Place and route
make bitstream    # Generate programming file
```

#### Synthesis (Intel Quartus)
```bash
make quartus-synth  # Run Quartus synthesis
```

## Usage Example

### Matrix Addition
```
# Send command: ADD two 4x4 matrices
Command: 0x01 0x44 0x44 0x44 0x44 0x03 0x00 0x00
# Matrix A + Matrix B -> Result Matrix
```

### Matrix Multiplication
```
# Send command: MUL 3x4 matrix with 4x2 matrix
Command: 0x03 0x34 0x34 0x42 0x03 0x00 0x00
# Matrix A (3x4) × Matrix B (4x2) = Result (3x2)
```

### Matrix Transposition
```
# Send command: TRANS 5x3 matrix
Command: 0x04 0x53 0x00 0x00 0x03 0x00 0x00
# Matrix A (5x3)ᵀ = Result (3x5)
```

## Performance Specifications

- **Clock Frequency**: 100 MHz
- **Matrix Size**: Up to 32×32
- **Data Type**: 32-bit fixed-point (16.16 format)
- **UART Speed**: 115200 baud
- **Resource Usage**: ~2000 LUTs, 32 DSP slices, 36 BRAMs (estimated)

### Operation Timing
- **Addition/Subtraction**: O(n²) cycles
- **Multiplication**: O(n³) cycles
- **Transposition**: O(n²) cycles

## Hardware Requirements

### Minimum FPGA Resources
- **Logic Elements**: 2000+ LUTs
- **DSP Blocks**: 32+ (for arithmetic operations)
- **Block RAM**: 36 Kb (for 32×32 matrices)
- **I/O Pins**: 10+ (UART, LEDs, clock, reset)

### Supported FPGA Families
- **Xilinx**: Artix-7, Kintex-7, Zynq-7000
- **Intel**: Cyclone V, Arria V, Stratix V
- **Lattice**: ECP5, CrossLink-NX

## Testing

### Test Coverage
- ✅ Matrix memory read/write operations
- ✅ All arithmetic operations (ADD, SUB, MUL, TRANS)
- ✅ UART communication protocol
- ✅ Error handling and validation
- ✅ Pipeline functionality
- ✅ Boundary conditions

### Running Tests
```bash
make test-all     # Comprehensive test suite
make lint         # Syntax checking
make stats        # Code statistics
```

## Troubleshooting

### Common Issues

1. **UART Communication Errors**
   - Check baud rate settings (115200)
   - Verify cable connections
   - Monitor status LEDs

2. **Memory Errors**
   - Check matrix dimension limits (≤32)
   - Verify memory initialization
   - Monitor error LED

3. **Synthesis Issues**
   - Check FPGA part number in constraints
   - Verify clock frequency constraints
   - Review resource utilization reports

### Debug Features
- Status LEDs for operation monitoring
- Debug state outputs
- UART error reporting
- Comprehensive testbenches

## Future Enhancements

- **Floating-Point Support**: IEEE 754 single/double precision
- **Larger Matrices**: Support for matrices >32×32
- **Advanced Operations**: Determinant, inverse, eigenvalues
- **Multiple Arithmetic Units**: Parallel processing
- **DMA Interface**: High-speed data transfer
- **Python API**: Host-side library for easy integration

## Contributing

1. Fork the repository
2. Create a feature branch
3. Add tests for new features
4. Ensure all tests pass
5. Submit a pull request

## License

This project is part of CS207 coursework and is intended for educational purposes.

## Acknowledgments

- CS207 Course Staff
- FPGA development community
- Open-source hardware tools

## References

- [Xilinx Vivado Documentation](https://www.xilinx.com/support/documentation-navigation/vivado-design-tools.html)
- [Intel Quartus Documentation](https://www.intel.com/content/www/us/en/software/programmable/quartus-prime/documentation.html)
- [Verilog HDL Reference](https://verilog.com/)
- [Fixed-Point Arithmetic](https://en.wikipedia.org/wiki/Fixed-point_arithmetic)
