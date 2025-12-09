# FPGA Matrix Calculator Serial Communication UI

A Python-based graphical user interface for communicating with the FPGA matrix calculator via UART serial port.

## Features

- **Serial Port Management**: Auto-detection and connection handling
- **Matrix Editor**: Grid-based input with validation (0-15 range for current 4-bit implementation)
- **Real-time Communication**: Send/receive matrix data with the FPGA
- **Protocol Flexibility**: Designed for both current simple protocol and future packet-based protocol
- **Status Monitoring**: Connection status, error reporting, and communication logging
- **Cross-platform**: Works on Windows, Linux, and macOS

## Installation

1. Install Python 3.7 or higher
2. Install required dependencies:
   ```bash
   pip install -r requirements.txt
   ```

## Usage

1. **Connect FPGA**: Ensure your FPGA board is connected via USB and programmed
2. **Run UI**: Execute the Python script:
   ```bash
   python matrix_calculator_ui.py
   ```
3. **Select Port**: Choose the appropriate serial port from the dropdown
4. **Connect**: Click "Connect" to establish serial communication
5. **Load Matrices**: Enter matrix values or load example matrices
6. **Send Data**: Click "Send Matrix A" or "Send Matrix B" to upload matrices
7. **Calculate**: Click "Calculate" to trigger FPGA operation
8. **Read Result**: Click "Read Result" to download the calculation result

## Protocol Configuration

The UI supports two protocol modes (easily switchable):

### Current Mode: Simple Byte-Stream Protocol
- Compatible with existing FSM.v implementation
- 5×4 matrices with 4-bit values (0-15)
- Byte-by-byte data transmission
- Simple calculation trigger

### Future Mode: Packet-Based Protocol (8-byte commands, 4-byte responses)
- Structured command packets
- Variable matrix dimensions (up to 32×32)
- 32-bit fixed-point data format (16.16)
- Status codes and metadata

## Key Modification Points

The code includes clearly marked modification points for customization:

1. **Protocol Version** (Line 45): Switch between "SIMPLE" and "PACKET" protocols
2. **Serial Configuration** (Lines 50-55): Adjust baud rate, timeout, etc.
3. **Matrix Dimensions** (Line 234): Change matrix size (rows/columns)
4. **Data Value Range** (Lines 239-241): Modify for different data formats
5. **Operation Codes** (Lines 280-290): Add new operations
6. **Data Transmission** (Lines 320-350): Change data format and transmission method
7. **Response Parsing** (Lines 370-400): Modify response handling
8. **Calculation Trigger** (Line 580): Customize calculation initiation

## Troubleshooting

### Connection Issues
- Ensure FPGA is powered and programmed
- Check serial port selection
- Verify baud rate matches FPGA configuration (115200)

### Communication Errors
- Check communication log for error messages
- Verify matrix values are within valid range (0-15)
- Ensure proper timing between operations

### Matrix Display Issues
- Verify matrix dimensions match FPGA configuration
- Check data format compatibility
- Monitor status indicators

## Architecture

```
matrix_calculator_ui.py
├── SerialInterface: UART communication management
├── MatrixWidget: Matrix display and input handling
├── ProtocolHandler: Communication protocol implementation
└── MainWindow: Main GUI application
```

## Compatibility Notes

- **Current Implementation**: Works with FSM.v and matrix_memory.v byte-stream protocol
- **UART Configuration**: 115200 baud, 8N1 format
- **Matrix Size**: 5×4 matrices (configurable)
- **Data Format**: 4-bit unsigned values (0-15)

## Future Enhancements

- Support for 32-bit fixed-point arithmetic (16.16 format)
- Variable matrix dimensions (up to 32×32)
- Additional matrix operations (transpose, determinant, etc.)
- Data visualization and plotting
- Batch operation support
- Configuration file support

## License

This project is part of the CS207 FPGA-Based Matrix Calculator course project.