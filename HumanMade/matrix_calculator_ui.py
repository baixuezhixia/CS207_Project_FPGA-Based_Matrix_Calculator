#!/usr/bin/env python3
"""
FPGA Matrix Calculator Serial Communication UI
Compatible with current FSM.v and matrix_memory.v implementation

This UI provides a graphical interface for communicating with the FPGA-based
matrix calculator via UART serial port.

Current Protocol: Simple byte-stream (compatible with existing FSM implementation)
Future Protocol: Packet-based (8-byte commands, 4-byte responses)

Author: CS207 Project Team
Date: 2025
"""

import tkinter as tk
from tkinter import ttk, messagebox, scrolledtext
import serial
import serial.tools.list_ports
import threading
import time
import struct
from typing import Optional, List, Tuple
import logging

# Configure logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

class SerialInterface:
    """
    UART Serial Communication Interface

    MODIFICATION POINT 1: Protocol Configuration
    - Change PROTOCOL_VERSION to switch between simple byte-stream and packet-based
    - Adjust BAUD_RATE if needed (currently 115200)
    - Modify TIMEOUT values based on your FPGA timing
    """

    # MODIFICATION POINT 1A: Protocol Version Selection
    PROTOCOL_VERSION = "SIMPLE"  # Options: "SIMPLE" or "PACKET"
    # PROTOCOL_VERSION = "PACKET"  # Uncomment for packet-based protocol

    # MODIFICATION POINT 1B: Serial Configuration
    BAUD_RATE = 115200
    BYTESIZE = serial.EIGHTBITS
    PARITY = serial.PARITY_NONE
    STOPBITS = serial.STOPBITS_ONE
    TIMEOUT = 1.0  # seconds
    READ_TIMEOUT = 0.1  # seconds for individual reads

    def __init__(self):
        self.serial_port: Optional[serial.Serial] = None
        self.connected = False
        self.read_thread = None
        self.reading = False

    def get_available_ports(self) -> List[str]:
        """Get list of available serial ports"""
        ports = serial.tools.list_ports.comports()
        return [port.device for port in ports]

    def connect(self, port: str, baudrate: int = None, bytesize: int = None, parity: str = None, stopbits: float = None) -> bool:
        """Connect to serial port with custom parameters"""
        try:
            # 连接前如已打开则先关闭
            if self.serial_port and self.serial_port.is_open:
                self.serial_port.close()
            # 打印调试信息
            logger.info(f"Trying to open port={port}, baudrate={baudrate}, bytesize={bytesize}, parity={parity}, stopbits={stopbits}")
            self.serial_port = serial.Serial(
                port=port,
                baudrate=baudrate if baudrate else self.BAUD_RATE,
                bytesize=bytesize if bytesize else self.BYTESIZE,
                parity=parity if parity else self.PARITY,
                stopbits=stopbits if stopbits else self.STOPBITS,
                timeout=self.TIMEOUT
            )
            self.connected = True
            logger.info(f"Connected to {port} at {baudrate if baudrate else self.BAUD_RATE} baud")
            return True
        except Exception as e:
            logger.error(f"Failed to connect to {port}: {e}")
            self.connected = False
            self.serial_port = None
            self.last_exception = str(e)  # 记录异常信息
            return False

    def disconnect(self):
        """Disconnect from serial port"""
        self.connected = False
        if self.serial_port and self.serial_port.is_open:
            self.serial_port.close()
            logger.info("Disconnected from serial port")

    def send_byte(self, data: int) -> bool:
        """Send single byte (current simple protocol)"""
        if not self.connected or not self.serial_port:
            return False
        try:
            self.serial_port.write(bytes([data]))
            return True
        except Exception as e:
            logger.error(f"Failed to send byte: {e}")
            return False

    def send_packet(self, operation: int, matrix_dims: List[int], data_type: int = 0x03) -> bool:
        """
        MODIFICATION POINT 2: Packet-Based Protocol
        Send 8-byte command packet (for future packet-based protocol)

        Command Format (8 bytes):
        Byte 0: Operation (0x01=ADD, 0x02=SUB, 0x03=MUL, 0x04=TRANS)
        Byte 1: Matrix A dimensions (upper=rows, lower=cols)
        Byte 2-4: Matrix dimensions (additional)
        Byte 5: Data type (0x03=32-bit fixed-point)
        Byte 6-7: Reserved
        """
        if self.PROTOCOL_VERSION != "PACKET":
            return False

        packet = struct.pack('BBBBBBBB',
                           operation,
                           matrix_dims[0] if matrix_dims else 0,
                           matrix_dims[1] if len(matrix_dims) > 1 else 0,
                           matrix_dims[2] if len(matrix_dims) > 2 else 0,
                           matrix_dims[3] if len(matrix_dims) > 3 else 0,
                           data_type,
                           0,  # Reserved
                           0)  # Reserved

        if not self.connected or not self.serial_port:
            return False

        try:
            self.serial_port.write(packet)
            logger.info(f"Sent packet: op={operation:x}, dims={matrix_dims}")
            return True
        except Exception as e:
            logger.error(f"Failed to send packet: {e}")
            return False

    def read_byte(self) -> Optional[int]:
        """Read single byte (current simple protocol)"""
        if not self.connected or not self.serial_port:
            return None
        try:
            if self.serial_port.in_waiting > 0:
                data = self.serial_port.read(1)
                if data:
                    return data[0]
            return None
        except Exception as e:
            logger.error(f"Failed to read byte: {e}")
            return None

    def read_response(self) -> Optional[Tuple[int, bytes]]:
        """
        MODIFICATION POINT 3: Response Parsing
        Read 4-byte response packet (for future packet-based protocol)

        Response Format (4 bytes):
        Byte 0: Status (0x00=success, 0x01=error, 0x02=busy)
        Byte 1-3: Result metadata
        """
        if self.PROTOCOL_VERSION != "PACKET":
            return None

        if not self.connected or not self.serial_port:
            return None

        try:
            if self.serial_port.in_waiting >= 4:
                response = self.serial_port.read(4)
                if len(response) == 4:
                    status = response[0]
                    metadata = response[1:4]
                    logger.info(f"Received response: status={status:x}, metadata={metadata.hex()}")
                    return (status, metadata)
            return None
        except Exception as e:
            logger.error(f"Failed to read response: {e}")
            return None


class MatrixWidget(tk.Frame):
    """
    Matrix Display and Input Widget

    MODIFICATION POINT 4: Matrix Configuration
    - Change MATRIX_ROWS and MATRIX_COLS for different matrix sizes
    - Modify MAX_VALUE based on data width (currently 4-bit = 0-15)
    - Update entry validation for different data formats
    """

    # MODIFICATION POINT 4A: Matrix Dimensions
    MATRIX_ROWS = 5  # Current: 5×4 matrices
    MATRIX_COLS = 4

    # MODIFICATION POINT 4B: Data Value Constraints
    MAX_VALUE = 15   # 4-bit unsigned (0-15)
    MIN_VALUE = 0
    # MAX_VALUE = 32767  # Uncomment for 16.16 fixed-point
    # MIN_VALUE = -32768

    def __init__(self, parent, title="Matrix", matrix_id=0, editable=True):
        super().__init__(parent)
        self.title = title
        self.matrix_id = matrix_id
        self.editable = editable
        self.entries = []
        self.setup_ui()

    def setup_ui(self):
        """Setup matrix grid UI"""
        # Title label
        title_label = tk.Label(self, text=f"{self.title} (Matrix {self.matrix_id})",
                              font=('Arial', 12, 'bold'))
        title_label.grid(row=0, column=0, columnspan=self.MATRIX_COLS, pady=5)

        # Create entry grid
        for i in range(self.MATRIX_ROWS):
            row_entries = []
            for j in range(self.MATRIX_COLS):
                entry = tk.Entry(self, width=5, justify='center',
                               font=('Arial', 10))
                entry.grid(row=i+1, column=j, padx=2, pady=2)

                if self.editable:
                    entry.insert(0, "0")
                    entry.config(validate='key')
                    entry.config(validatecommand=(self.register(self.validate_input), '%P'))
                else:
                    entry.insert(0, "0")
                    entry.config(state='readonly')

                row_entries.append(entry)
            self.entries.append(row_entries)

    def validate_input(self, value):
        """Validate matrix input values"""
        if value == "":
            return True
        try:
            num = int(value)
            return self.MIN_VALUE <= num <= self.MAX_VALUE
        except ValueError:
            return False

    def get_matrix_data(self) -> List[List[int]]:
        """Get matrix data as 2D list"""
        data = []
        for i in range(self.MATRIX_ROWS):
            row = []
            for j in range(self.MATRIX_COLS):
                try:
                    value = int(self.entries[i][j].get())
                    row.append(value)
                except ValueError:
                    row.append(0)
            data.append(row)
        return data

    def set_matrix_data(self, data: List[List[int]]):
        """Set matrix data from 2D list"""
        for i in range(min(len(data), self.MATRIX_ROWS)):
            for j in range(min(len(data[i]), self.MATRIX_COLS)):
                self.entries[i][j].config(state='normal')
                self.entries[i][j].delete(0, tk.END)
                self.entries[i][j].insert(0, str(data[i][j]))
                if not self.editable:
                    self.entries[i][j].config(state='readonly')

    def clear(self):
        """Clear all matrix entries"""
        for i in range(self.MATRIX_ROWS):
            for j in range(self.MATRIX_COLS):
                self.entries[i][j].config(state='normal')
                self.entries[i][j].delete(0, tk.END)
                self.entries[i][j].insert(0, "0")
                if not self.editable:
                    self.entries[i][j].config(state='readonly')


class ProtocolHandler:
    """
    Communication Protocol Handler

    MODIFICATION POINT 5: Protocol Logic
    - Modify state machine to match your FSM.v implementation
    - Add new operation codes as needed
    - Update command/response handling for your specific protocol
    """

    # MODIFICATION POINT 5A: Operation Codes
    # Current simple protocol operations
    OP_READ_MATRIX = 0x01
    OP_WRITE_MATRIX = 0x02
    OP_CALCULATE = 0x03

    # MODIFICATION POINT 5B: Future packet-based operation codes
    # Uncomment for packet-based protocol
    # OP_ADD = 0x01
    # OP_SUB = 0x02
    # OP_MUL = 0x03
    # OP_TRANS = 0x04

    # MODIFICATION POINT 5C: FSM State Mapping
    # Map protocol operations to FSM states
    STATE_MAPPING = {
        "IDLE": 0,
        "MENU": 1,
        "MATRIX_INPUT": 2,
        "MATRIX_SHOW": 3,
        "CALC": 7,
        "FINISH": 9,
        "ERROR": 8
    }

    def __init__(self, serial_interface: SerialInterface):
        self.serial = serial_interface
        self.current_state = "IDLE"

    def send_matrix_data(self, matrix_data: List[List[int]], matrix_id: int) -> bool:
        """
        MODIFICATION POINT 6: Matrix Data Transmission
        Send matrix data to FPGA

        Current: Simple byte-by-byte transmission
        Future: Could implement burst mode or packet-based transmission
        """
        success = True

        # MODIFICATION POINT 6A: Data Format Selection
        # Current: Send as individual bytes (4-bit values)
        for row in matrix_data:
            for value in row:
                if not self.serial.send_byte(value & 0xFF):
                    success = False
                    break
                time.sleep(0.01)  # Small delay for FPGA processing

        # MODIFICATION POINT 6B: Future Data Format
        # Uncomment for 32-bit fixed-point transmission
        # for row in matrix_data:
        #     for value in row:
        #         # Convert to 32-bit fixed-point (16.16 format)
        #         fixed_point = int(value * 65536)  # Scale by 2^16
        #         packet = struct.pack('>I', fixed_point)
        #         if not self.serial.send_byte(packet[0]) or \
        #            not self.serial.send_byte(packet[1]) or \
        #            not self.serial.send_byte(packet[2]) or \
        #            not self.serial.send_byte(packet[3]):
        #             success = False
        #             break

        return success

    def read_matrix_data(self, matrix_id: int) -> Optional[List[List[int]]]:
        """
        MODIFICATION POINT 7: Matrix Data Reception
        Read matrix data from FPGA

        Current: Read byte-by-byte with simple synchronization
        Future: Could implement buffered reading or packet-based reception
        """
        matrix_data = []
        rows = MatrixWidget.MATRIX_ROWS
        cols = MatrixWidget.MATRIX_COLS

        # MODIFICATION POINT 7A: Reading Strategy
        # Current: Simple timeout-based reading
        timeout = time.time() + 2.0  # 2 second timeout

        for i in range(rows):
            row = []
            for j in range(cols):
                while time.time() < timeout:
                    byte_data = self.serial.read_byte()
                    if byte_data is not None:
                        row.append(byte_data)
                        break
                    time.sleep(0.01)
                else:
                    logger.warning(f"Timeout reading matrix element [{i}][{j}]")
                    row.append(0)
            matrix_data.append(row)

        # MODIFICATION POINT 7B: Future Reading Strategy
        # Uncomment for packet-based reading with proper synchronization
        # response = self.serial.read_response()
        # if response and response[0] == 0x00:  # Success status
        #     # Parse response data
        #     pass

        return matrix_data if matrix_data else None


class MainWindow(tk.Tk):
    """Main Application Window"""

    def __init__(self):
        super().__init__()
        self.title("FPGA Matrix Calculator - Serial Communication UI")
        self.geometry("1000x700")

        # Initialize components
        self.serial_interface = SerialInterface()
        self.protocol_handler = ProtocolHandler(self.serial_interface)

        self.setup_ui()
        self.update_serial_ports()

    def setup_ui(self):
        """Setup main UI components"""
        # Main container
        main_frame = ttk.Frame(self)
        main_frame.pack(fill=tk.BOTH, expand=True, padx=10, pady=10)

        # Left panel - Connection and control
        left_panel = ttk.Frame(main_frame)
        left_panel.pack(side=tk.LEFT, fill=tk.Y, padx=(0, 10))

        # Connection frame
        conn_frame = ttk.LabelFrame(left_panel, text="Serial Connection", padding=10)
        conn_frame.pack(fill=tk.X, pady=(0, 10))

        ttk.Label(conn_frame, text="Port:").grid(row=0, column=0, sticky='w')
        self.port_var = tk.StringVar()
        self.port_combo = ttk.Combobox(conn_frame, textvariable=self.port_var, width=15, state="readonly")
        self.port_combo.grid(row=0, column=1, padx=5)

        # 新增波特率选择
        ttk.Label(conn_frame, text="Baud:").grid(row=1, column=0, sticky='w')
        self.baud_var = tk.StringVar(value="115200")
        self.baud_combo = ttk.Combobox(conn_frame, textvariable=self.baud_var, width=10,
                                       values=["9600", "19200", "38400", "57600", "115200", "230400", "460800", "921600"])
        self.baud_combo.grid(row=1, column=1, padx=5)

        # 新增数据位选择
        ttk.Label(conn_frame, text="Data Bits:").grid(row=2, column=0, sticky='w')
        self.bytesize_var = tk.StringVar(value="8")
        self.bytesize_combo = ttk.Combobox(conn_frame, textvariable=self.bytesize_var, width=10,
                                           values=["5", "6", "7", "8"])
        self.bytesize_combo.grid(row=2, column=1, padx=5)

        # 新增校验位选择
        ttk.Label(conn_frame, text="Parity:").grid(row=3, column=0, sticky='w')
        self.parity_var = tk.StringVar(value="N")
        self.parity_combo = ttk.Combobox(conn_frame, textvariable=self.parity_var, width=10,
                                         values=["N", "E", "O", "M", "S"])
        self.parity_combo.grid(row=3, column=1, padx=5)

        # 新增停止位选择
        ttk.Label(conn_frame, text="Stop Bits:").grid(row=4, column=0, sticky='w')
        self.stopbits_var = tk.StringVar(value="1")
        self.stopbits_combo = ttk.Combobox(conn_frame, textvariable=self.stopbits_var, width=10,
                                           values=["1", "1.5", "2"])
        self.stopbits_combo.grid(row=4, column=1, padx=5)

        self.connect_btn = ttk.Button(conn_frame, text="Connect", command=self.toggle_connection)
        self.connect_btn.grid(row=0, column=2, padx=5, rowspan=2, sticky='ns')

        self.refresh_btn = ttk.Button(conn_frame, text="Refresh", command=self.update_serial_ports, width=8)
        self.refresh_btn.grid(row=0, column=3, padx=5, rowspan=2, sticky='ns')

        # Status frame
        status_frame = ttk.LabelFrame(left_panel, text="Status", padding=10)
        status_frame.pack(fill=tk.X, pady=(0, 10))

        self.status_label = ttk.Label(status_frame, text="Disconnected", foreground="red")
        self.status_label.pack()

        self.protocol_label = ttk.Label(status_frame,
                                       text=f"Protocol: {self.serial_interface.PROTOCOL_VERSION}")
        self.protocol_label.pack()

        # Control frame
        control_frame = ttk.LabelFrame(left_panel, text="Matrix Operations", padding=10)
        control_frame.pack(fill=tk.X, pady=(0, 10))

        ttk.Button(control_frame, text="Send Matrix A",
                  command=lambda: self.send_matrix(0)).pack(fill=tk.X, pady=2)
        ttk.Button(control_frame, text="Send Matrix B",
                  command=lambda: self.send_matrix(1)).pack(fill=tk.X, pady=2)
        ttk.Button(control_frame, text="Read Result",
                  command=lambda: self.read_matrix(2)).pack(fill=tk.X, pady=2)
        ttk.Button(control_frame, text="Calculate",
                  command=self.calculate).pack(fill=tk.X, pady=2)

        # Log frame
        log_frame = ttk.LabelFrame(left_panel, text="Communication Log", padding=10)
        log_frame.pack(fill=tk.BOTH, expand=True)

        self.log_text = scrolledtext.ScrolledText(log_frame, height=15, width=30)
        self.log_text.pack(fill=tk.BOTH, expand=True)

        # Right panel - Matrix displays
        right_panel = ttk.Frame(main_frame)
        right_panel.pack(side=tk.RIGHT, fill=tk.BOTH, expand=True)

        # Matrix A
        self.matrix_a = MatrixWidget(right_panel, title="Matrix A", matrix_id=0, editable=True)
        self.matrix_a.grid(row=0, column=0, padx=10, pady=10, sticky='n')

        # Matrix B
        self.matrix_b = MatrixWidget(right_panel, title="Matrix B", matrix_id=1, editable=True)
        self.matrix_b.grid(row=0, column=1, padx=10, pady=10, sticky='n')

        # Result Matrix
        self.matrix_result = MatrixWidget(right_panel, title="Result", matrix_id=2, editable=False)
        self.matrix_result.grid(row=1, column=0, columnspan=2, padx=10, pady=10)

        # Control buttons for matrices
        matrix_control_frame = ttk.Frame(right_panel)
        matrix_control_frame.grid(row=2, column=0, columnspan=2, pady=10)

        ttk.Button(matrix_control_frame, text="Load Example A",
                  command=self.load_example_a).pack(side=tk.LEFT, padx=5)
        ttk.Button(matrix_control_frame, text="Load Example B",
                  command=self.load_example_b).pack(side=tk.LEFT, padx=5)
        ttk.Button(matrix_control_frame, text="Clear All",
                  command=self.clear_all_matrices).pack(side=tk.LEFT, padx=5)

    def update_serial_ports(self):
        """Update available serial ports list"""
        ports = self.serial_interface.get_available_ports()
        self.port_combo['values'] = ports
        logger.info(f"Available serial ports: {ports}")
        if ports:
            self.port_var.set(ports[0])
        else:
            self.port_var.set("")

    def toggle_connection(self):
        """Toggle serial connection"""
        if self.serial_interface.connected:
            self.disconnect()
        else:
            self.connect()

    def connect(self):
        """Connect to serial port"""
        port = self.port_var.get()
        ports = self.serial_interface.get_available_ports()
        if not port:
            messagebox.showwarning("No Port", "Please select a serial port")
            return
        if port not in ports:
            messagebox.showerror("Port Error", f"Port '{port}' is not available.\nAvailable ports: {ports}")
            return

        # 读取用户选择的串口参数
        baudrate = int(self.baud_var.get())
        bytesize_map = {"5": serial.FIVEBITS, "6": serial.SIXBITS, "7": serial.SEVENBITS, "8": serial.EIGHTBITS}
        bytesize = bytesize_map.get(self.bytesize_var.get(), serial.EIGHTBITS)
        parity_map = {"N": serial.PARITY_NONE, "E": serial.PARITY_EVEN, "O": serial.PARITY_ODD, "M": serial.PARITY_MARK, "S": serial.PARITY_SPACE}
        parity = parity_map.get(self.parity_var.get(), serial.PARITY_NONE)
        stopbits_map = {"1": serial.STOPBITS_ONE, "1.5": serial.STOPBITS_ONE_POINT_FIVE, "2": serial.STOPBITS_TWO}
        stopbits = stopbits_map.get(self.stopbits_var.get(), serial.STOPBITS_ONE)

        # 检查参数类型
        if not isinstance(bytesize, int):
            messagebox.showerror("Parameter Error", "Invalid data bits setting")
            return
        if not isinstance(parity, str):
            messagebox.showerror("Parameter Error", "Invalid parity setting")
            return
        if not isinstance(stopbits, float) and not isinstance(stopbits, int):
            messagebox.showerror("Parameter Error", "Invalid stop bits setting")
            return

        if self.serial_interface.connect(port, baudrate, bytesize, parity, stopbits):
            self.connect_btn.config(text="Disconnect")
            self.status_label.config(text="Connected", foreground="green")
            self.port_combo.config(state='disabled')
            self.refresh_btn.config(state='disabled')
            self.baud_combo.config(state='disabled')
            self.bytesize_combo.config(state='disabled')
            self.parity_combo.config(state='disabled')
            self.stopbits_combo.config(state='disabled')
            self.log_message(f"Connected to {port} ({baudrate},{self.bytesize_var.get()},{self.parity_var.get()},{self.stopbits_var.get()})")
        else:
            # 显示详细异常信息
            err_msg = getattr(self.serial_interface, "last_exception", "Unknown error")
            messagebox.showerror("Connection Failed", f"Failed to connect to {port}\n\n{err_msg}")

    def disconnect(self):
        """Disconnect from serial port"""
        self.serial_interface.disconnect()
        self.connect_btn.config(text="Connect")
        self.status_label.config(text="Disconnected", foreground="red")
        self.port_combo.config(state='normal')
        self.refresh_btn.config(state='normal')
        self.baud_combo.config(state='normal')
        self.bytesize_combo.config(state='normal')
        self.parity_combo.config(state='normal')
        self.stopbits_combo.config(state='normal')
        self.log_message("Disconnected")

    def send_matrix(self, matrix_id: int):
        """Send matrix data to FPGA"""
        if not self.serial_interface.connected:
            messagebox.showwarning("Not Connected", "Please connect to serial port first")
            return

        # Get matrix data
        if matrix_id == 0:
            matrix_data = self.matrix_a.get_matrix_data()
            matrix_name = "A"
        else:
            matrix_data = self.matrix_b.get_matrix_data()
            matrix_name = "B"

        # Send data
        self.log_message(f"Sending Matrix {matrix_name}...")
        if self.protocol_handler.send_matrix_data(matrix_data, matrix_id):
            self.log_message(f"Matrix {matrix_name} sent successfully")
        else:
            messagebox.showerror("Send Failed", f"Failed to send Matrix {matrix_name}")
            self.log_message(f"Failed to send Matrix {matrix_name}")

    def read_matrix(self, matrix_id: int):
        """Read matrix data from FPGA"""
        if not self.serial_interface.connected:
            messagebox.showwarning("Not Connected", "Please connect to serial port first")
            return

        self.log_message("Reading result matrix...")
        matrix_data = self.protocol_handler.read_matrix_data(matrix_id)

        if matrix_data:
            self.matrix_result.set_matrix_data(matrix_data)
            self.log_message("Result matrix read successfully")
        else:
            messagebox.showerror("Read Failed", "Failed to read result matrix")
            self.log_message("Failed to read result matrix")

    def calculate(self):
        """Trigger calculation on FPGA"""
        if not self.serial_interface.connected:
            messagebox.showwarning("Not Connected", "Please connect to serial port first")
            return

        self.log_message("Triggering calculation...")
        # MODIFICATION POINT 8: Calculation Trigger
        # Current: Send simple byte to trigger calculation
        # Future: Could send structured command with operation type
        if self.serial_interface.send_byte(0xAA):  # Calculation trigger
            self.log_message("Calculation triggered")
            # Wait a bit then read result
            self.after(1000, lambda: self.read_matrix(2))
        else:
            messagebox.showerror("Calculation Failed", "Failed to trigger calculation")
            self.log_message("Failed to trigger calculation")

    def load_example_a(self):
        """Load example matrix A"""
        example = [
            [1, 2, 3, 4],
            [5, 6, 7, 8],
            [9, 10, 11, 12],
            [13, 14, 15, 1],
            [2, 3, 4, 5]
        ]
        self.matrix_a.set_matrix_data(example)
        self.log_message("Loaded example Matrix A")

    def load_example_b(self):
        """Load example matrix B"""
        example = [
            [15, 14, 13, 12],
            [11, 10, 9, 8],
            [7, 6, 5, 4],
            [3, 2, 1, 15],
            [14, 13, 12, 11]
        ]
        self.matrix_b.set_matrix_data(example)
        self.log_message("Loaded example Matrix B")

    def clear_all_matrices(self):
        """Clear all matrices"""
        self.matrix_a.clear()
        self.matrix_b.clear()
        self.matrix_result.clear()
        self.log_message("Cleared all matrices")

    def log_message(self, message: str):
        """Log message to text widget"""
        timestamp = time.strftime("%H:%M:%S")
        self.log_text.insert(tk.END, f"[{timestamp}] {message}\n")
        self.log_text.see(tk.END)


def main():
    """Main application entry point"""
    app = MainWindow()

    # Handle window close
    def on_closing():
        if app.serial_interface.connected:
            app.serial_interface.disconnect()
        app.destroy()

    app.protocol("WM_DELETE_WINDOW", on_closing)

    # Start application
    app.mainloop()


if __name__ == "__main__":
    main()