import tkinter as tk
from tkinter import ttk, scrolledtext, messagebox
import serial
import serial.tools.list_ports
import threading
import time

class UARTAssistant:
    def __init__(self, root):
        self.root = root
        self.root.title("Python UART Assistant")
        self.root.geometry("800x600")
        self.root.configure(bg="#f0f0f0")

        self.serial_port = None
        self.is_open = False
        self.read_thread = None

        # Style configuration
        style = ttk.Style()
        style.theme_use('clam')
        style.configure("TLabel", background="#f0f0f0", font=("Arial", 10))
        style.configure("TButton", font=("Arial", 10, "bold"))
        style.configure("TFrame", background="#f0f0f0")

        self.create_widgets()

    def create_widgets(self):
        # Main Layout: Left (Settings) and Right (Data)
        main_frame = ttk.Frame(self.root, padding="10")
        main_frame.pack(fill=tk.BOTH, expand=True)

        # --- Left Panel: Settings ---
        settings_frame = ttk.LabelFrame(main_frame, text="Settings", padding="10")
        settings_frame.pack(side=tk.LEFT, fill=tk.Y, padx=(0, 10))

        # Port
        ttk.Label(settings_frame, text="Port:").grid(row=0, column=0, sticky=tk.W, pady=5)
        self.port_combo = ttk.Combobox(settings_frame, width=15)
        self.port_combo.grid(row=0, column=1, pady=5)
        self.port_combo.bind('<Button-1>', self.refresh_ports)

        # Baud Rate
        ttk.Label(settings_frame, text="Baud Rate:").grid(row=1, column=0, sticky=tk.W, pady=5)
        self.baud_combo = ttk.Combobox(settings_frame, width=15, values=[
            "9600", "19200", "38400", "57600", "115200", "230400", "460800", "921600"
        ])
        self.baud_combo.current(4) # Default 115200
        self.baud_combo.grid(row=1, column=1, pady=5)

        # Data Bits
        ttk.Label(settings_frame, text="Data Bits:").grid(row=2, column=0, sticky=tk.W, pady=5)
        self.data_bits_combo = ttk.Combobox(settings_frame, width=15, values=["5", "6", "7", "8"])
        self.data_bits_combo.current(3) # Default 8
        self.data_bits_combo.grid(row=2, column=1, pady=5)

        # Parity
        ttk.Label(settings_frame, text="Parity:").grid(row=3, column=0, sticky=tk.W, pady=5)
        self.parity_combo = ttk.Combobox(settings_frame, width=15, values=["None", "Even", "Odd", "Mark", "Space"])
        self.parity_combo.current(0) # Default None
        self.parity_combo.grid(row=3, column=1, pady=5)

        # Stop Bits
        ttk.Label(settings_frame, text="Stop Bits:").grid(row=4, column=0, sticky=tk.W, pady=5)
        self.stop_bits_combo = ttk.Combobox(settings_frame, width=15, values=["1", "1.5", "2"])
        self.stop_bits_combo.current(0) # Default 1
        self.stop_bits_combo.grid(row=4, column=1, pady=5)

        # Control Buttons
        self.btn_open = ttk.Button(settings_frame, text="Open Port", command=self.toggle_port)
        self.btn_open.grid(row=5, column=0, columnspan=2, pady=20, sticky=tk.EW)

        # --- Right Panel: Data Display & Input ---
        data_frame = ttk.Frame(main_frame)
        data_frame.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)

        # Receive Area
        recv_label_frame = ttk.Frame(data_frame)
        recv_label_frame.pack(fill=tk.X)
        ttk.Label(recv_label_frame, text="Received Data:").pack(side=tk.LEFT)
        ttk.Button(recv_label_frame, text="Clear", command=self.clear_recv).pack(side=tk.RIGHT)

        self.txt_recv = scrolledtext.ScrolledText(data_frame, height=15, state='disabled', bg="#ffffff", font=("Consolas", 10))
        self.txt_recv.pack(fill=tk.BOTH, expand=True, pady=(5, 10))

        # Send Area
        send_label_frame = ttk.Frame(data_frame)
        send_label_frame.pack(fill=tk.X)
        ttk.Label(send_label_frame, text="Send Data (ASCII):").pack(side=tk.LEFT)
        ttk.Button(send_label_frame, text="Clear", command=self.clear_send).pack(side=tk.RIGHT)

        self.txt_send = tk.Text(data_frame, height=5, bg="#ffffff", font=("Consolas", 10))
        self.txt_send.pack(fill=tk.X, pady=(5, 10))

        # Send Button
        self.btn_send = ttk.Button(data_frame, text="Send", command=self.send_data, state='disabled')
        self.btn_send.pack(fill=tk.X, pady=5)

        # Status Bar
        self.status_var = tk.StringVar()
        self.status_var.set("Ready")
        status_bar = ttk.Label(self.root, textvariable=self.status_var, relief=tk.SUNKEN, anchor=tk.W)
        status_bar.pack(side=tk.BOTTOM, fill=tk.X)

        # Initial port scan
        self.refresh_ports()

    def refresh_ports(self, event=None):
        ports = serial.tools.list_ports.comports()
        port_list = [port.device for port in ports]
        self.port_combo['values'] = port_list
        if port_list and not self.port_combo.get():
            self.port_combo.current(0)

    def get_parity(self, str_val):
        map_parity = {
            "None": serial.PARITY_NONE,
            "Even": serial.PARITY_EVEN,
            "Odd": serial.PARITY_ODD,
            "Mark": serial.PARITY_MARK,
            "Space": serial.PARITY_SPACE
        }
        return map_parity.get(str_val, serial.PARITY_NONE)

    def get_stopbits(self, str_val):
        map_stop = {
            "1": serial.STOPBITS_ONE,
            "1.5": serial.STOPBITS_ONE_POINT_FIVE,
            "2": serial.STOPBITS_TWO
        }
        return map_stop.get(str_val, serial.STOPBITS_ONE)

    def toggle_port(self):
        if not self.is_open:
            # Open Port
            port = self.port_combo.get()
            if not port:
                messagebox.showerror("Error", "Please select a COM port.")
                return

            try:
                self.serial_port = serial.Serial(
                    port=port,
                    baudrate=int(self.baud_combo.get()),
                    bytesize=int(self.data_bits_combo.get()),
                    parity=self.get_parity(self.parity_combo.get()),
                    stopbits=self.get_stopbits(self.stop_bits_combo.get()),
                    timeout=0.1
                )
                self.is_open = True
                self.btn_open.config(text="Close Port")
                self.btn_send.config(state='normal')
                self.status_var.set(f"Connected to {port}")
                
                # Start reading thread
                self.read_thread = threading.Thread(target=self.read_loop, daemon=True)
                self.read_thread.start()

            except Exception as e:
                messagebox.showerror("Connection Error", str(e))
        else:
            # Close Port
            self.is_open = False
            if self.serial_port:
                self.serial_port.close()
            self.btn_open.config(text="Open Port")
            self.btn_send.config(state='disabled')
            self.status_var.set("Disconnected")

    def read_loop(self):
        while self.is_open and self.serial_port and self.serial_port.is_open:
            try:
                if self.serial_port.in_waiting > 0:
                    data = self.serial_port.read(self.serial_port.in_waiting)
                    # Decode bytes to string, replace errors to avoid crash
                    text_data = data.decode('utf-8', errors='replace')
                    self.root.after(0, self.append_text, text_data)
                time.sleep(0.01)
            except Exception as e:
                print(f"Read Error: {e}")
                break

    def append_text(self, text):
        self.txt_recv.config(state='normal')
        self.txt_recv.insert(tk.END, text)
        self.txt_recv.see(tk.END)
        self.txt_recv.config(state='disabled')

    def send_data(self):
        if self.is_open and self.serial_port:
            data_to_send = self.txt_send.get("1.0", tk.END).strip() # Remove trailing newline from Text widget
            if data_to_send:
                try:
                    # Sending as ASCII (utf-8)
                    self.serial_port.write(data_to_send.encode('utf-8'))
                except Exception as e:
                    messagebox.showerror("Send Error", str(e))

    def clear_recv(self):
        self.txt_recv.config(state='normal')
        self.txt_recv.delete("1.0", tk.END)
        self.txt_recv.config(state='disabled')

    def clear_send(self):
        self.txt_send.delete("1.0", tk.END)

if __name__ == "__main__":
    root = tk.Tk()
    app = UARTAssistant(root)
    root.mainloop()
