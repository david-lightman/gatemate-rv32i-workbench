#!/usr/bin/env python3
"""
Cross-platform HTTP-to-UART bridge for GateMate RV32I Workbench.
Works on Windows (via pyserial), macOS, and Linux.
"""

import argparse
import glob
import http.server
import json
import os
import sys
import threading
import time

SERIAL_LOCK = threading.Lock()
SERIAL_CONN = None
PREFERRED_PORT = ""
BAUD_RATE = 115200


def open_serial(port: str, baud: int):
    try:
        import serial  # type: ignore

        s = serial.Serial(port, baudrate=baud, timeout=1.5)
        s.reset_input_buffer()

        class PySerialWrap:
            def __init__(self):
                self.port = port

            def send_cmd(self, cmd: str, timeout: float = 1.5) -> str:
                s.write((cmd.strip() + "\n").encode("ascii"))
                line = s.readline().decode("utf-8", errors="replace").strip()
                if not line:
                    if os.name == "posix" and not os.path.exists(self.port):
                        raise ConnectionError("DISCONNECTED")
                    raise TimeoutError(f"UART timeout waiting for response to: {cmd}")
                return line

            def close(self):
                try:
                    s.close()
                except Exception:
                    pass

        return PySerialWrap()
    except ImportError:
        if os.name != "posix":
            raise RuntimeError(
                "pyserial is required on Windows. Install with: pip install pyserial"
            )
        import select
        import termios

        class PosixSerial:
            def __init__(self, p: str, b: int):
                self.port = p
                self.fd = os.open(p, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
                attrs = termios.tcgetattr(self.fd)
                attrs[0] = 0
                attrs[1] = 0
                attrs[2] = termios.CS8 | termios.CREAD | termios.CLOCAL
                attrs[3] = 0
                speed = getattr(termios, f"B{b}", termios.B115200)
                attrs[4] = speed
                attrs[5] = speed
                attrs[6][termios.VMIN] = 0
                attrs[6][termios.VTIME] = 0
                termios.tcsetattr(self.fd, termios.TCSANOW, attrs)
                termios.tcflush(self.fd, termios.TCIOFLUSH)

            def send_cmd(self, cmd: str, timeout: float = 1.5) -> str:
                os.write(self.fd, (cmd.strip() + "\n").encode("ascii"))
                buf = bytearray()
                end = time.monotonic() + timeout
                while time.monotonic() < end:
                    r, _, _ = select.select([self.fd], [], [], 0.05)
                    if r:
                        chunk = os.read(self.fd, 1024)
                        if not chunk:
                            raise ConnectionError("DISCONNECTED")
                        buf.extend(chunk)
                        if b"\n" in buf:
                            line, _, _ = buf.partition(b"\n")
                            return line.decode("utf-8", errors="replace").strip()
                raise TimeoutError(f"UART timeout waiting for response to: {cmd}")

            def close(self):
                try:
                    os.close(self.fd)
                except Exception:
                    pass

        return PosixSerial(port, baud)


def find_port(preferred: str) -> str:
    if preferred and (os.name != "posix" or os.path.exists(preferred)):
        return preferred
    if os.name == "posix":
        for pattern in ("/dev/cu.usbmodem*", "/dev/tty.usbmodem*", "/dev/ttyACM*", "/dev/ttyUSB*"):
            matches = sorted(glob.glob(pattern))
            if matches:
                # GateMateA1-EVB exposes 2 USB interfaces; the higher-numbered one is usually UART
                return matches[-1] if len(matches) > 1 and "usbmodem" in matches[0] else matches[0]
        return "/dev/cu.usbmodem1102"
    try:
        from serial.tools import list_ports  # type: ignore

        ports = list(list_ports.comports())
        for p in ports:
            if p.vid in (0x2E8A, 0x1209) or "USB" in (p.description or "").upper():
                return p.device
        if ports:
            return ports[-1].device
    except ImportError:
        pass
    return "COM3"


class MonitorHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def _send_json(self, code: int, obj: dict):
        data = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path in ("/", "/index.html"):
            html_path = os.path.join(os.path.dirname(__file__), "index.html")
            with open(html_path, "rb") as f:
                data = f.read()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        else:
            self.send_error(404)

    def do_POST(self):
        if self.path != "/api/cmd":
            self.send_error(404)
            return
        length = int(self.headers.get("Content-Length", 0))
        body = json.loads(self.rfile.read(length).decode("utf-8"))
        cmd = body.get("cmd", "").strip()
        if not cmd:
            self._send_json(400, {"ok": False, "err": "empty command"})
            return
        with SERIAL_LOCK:
            global SERIAL_CONN
            if SERIAL_CONN is None:
                try:
                    SERIAL_CONN = open_serial(find_port(PREFERRED_PORT), BAUD_RATE)
                except Exception:
                    self._send_json(503, {"ok": False, "err": "DISCONNECTED"})
                    return
            try:
                raw = SERIAL_CONN.send_cmd(cmd)
                self._send_json(200, json.loads(raw))
            except TimeoutError as exc:
                self._send_json(504, {"ok": False, "err": str(exc)})
            except Exception:
                SERIAL_CONN.close()
                SERIAL_CONN = None
                self._send_json(503, {"ok": False, "err": "DISCONNECTED"})


def main():
    global SERIAL_CONN, PREFERRED_PORT, BAUD_RATE
    parser = argparse.ArgumentParser(description="RV32I Workbench Server")
    parser.add_argument("--port", default="", help="Serial device (e.g. /dev/cu.usbmodem1102, /dev/ttyACM0, COM3)")
    parser.add_argument("--baud", type=int, default=115200)
    parser.add_argument("--http", type=int, default=8080)
    args = parser.parse_args()

    PREFERRED_PORT = args.port
    BAUD_RATE = args.baud
    port = find_port(PREFERRED_PORT)
    try:
        SERIAL_CONN = open_serial(port, args.baud)
        print(f"[workbench] Connected to {port} @ {args.baud} baud")
    except Exception as exc:
        print(f"[workbench] WARNING: Could not open {port}: {exc}", file=sys.stderr)

    srv = http.server.ThreadingHTTPServer(("127.0.0.1", args.http), MonitorHandler)
    print(f"[workbench] Open http://127.0.0.1:{args.http} in your browser")
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        print("\nShutting down.")


if __name__ == "__main__":
    main()
