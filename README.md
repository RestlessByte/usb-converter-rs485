# Dynamic RS-485 Modbus RTU Engine

A lightweight, high-performance POSIX-compliant Bash utility designed for field automation engineers and PLC programmers. It automates Modbus RTU device discovery across multiple baud rates and provides direct hardware register interaction without graphical tools.

## Key Features

* **Hot-Plug USB Tracking:** Automatically monitors, binds, and heals connections to active `/dev/ttyACM*` or `/dev/ttyUSB*` ports on the fly.
* **Multi-Baud Auto-Discovery:** Scans the RS-485 network across standard industrial speeds (`9600`, `19200`, `115200` bps) and instantly parses device states (Relay loop configurations, VFD frequencies, and telemetry).
* **Speed Auto-Alignment:** Dynamically locks onto the exact baud rate of the discovered device during Read/Write operations.
* **Direct Payload Injection:** Supports zero-overhead Modbus function execution (`01`, `03`, `05`, `06`) with clean, stripped log outputs.
* **Broadcast Node Overwrite:** Injects raw Python hexadecimal sequences via Address `0` to force-reconfigure bricked or unknown Slave IDs.
* **POSIX Stability:** Built entirely without non-standard Bash arrays or conditional extensions. Retains structural integrity during shell drops or abrupt `Ctrl+C` signal cancellation.

## Quick Deployment

Ensure `mbpoll` and `python3-serial` are available on your system, then launch the engine:
