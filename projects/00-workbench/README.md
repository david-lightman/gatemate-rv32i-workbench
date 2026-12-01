# Project 0: Lab Workbench Setup

**Goal:** Stand up and verify the classroom/lab tools—your GateMate FPGA, USB-C serial link, Dual-Port BRAM, and Web Monitor—no prior FPGA or CPU knowledge required.

## What's Inside `rv32i.v`
An empty CPU socket (`dbg_caps = 4'b0000`). No RISC-V CPU logic is built yet, so the monitor honestly reports **`CPU: N/A`** for `PC`, `IR`, `FSM`, and `x0–x31` while proving that your FPGA, USB-C link, and 16 KB Dual-Port BRAM work.

## Verify It Works
1. Build and flash from the repo root:
   ```bash
   python3 wb.py build projects/00-workbench
   python3 wb.py flash projects/00-workbench
   python3 wb.py ui
   ```
2. Open **http://127.0.0.1:8080**. You should see **`FPGA: CONNECTED`**, **`CPU: N/A`**, `PC: N/A`, `IR: N/A`, and `x0–x31: N/A` (with Step/Run disabled).
3. Click **Assemble & Load** on the starter `NOP / NOP / EBREAK` snippet to verify that **16 KB Dual-Port BRAM** loads and reads back cleanly (`0x0000: 00000013`, `0x0004: 00000013`, `0x0008: 00100073`).

## Note: Why Is Code Loaded at `0x0000`?
If you're used to desktop programming (Linux, macOS, Windows), seeing your program land at address `0x0000` can look surprising—on a desktop OS, address `0x0` is an unmapped virtual guard page (to catch `NULL` pointer dereferences), and an OS loader places programs at higher virtual addresses using an MMU.

Here, there is **no OS, no MMU, and no virtual memory**:
- Clicking **Assemble & Load** writes your machine code directly into the FPGA's **16 KB Dual-Port BRAM** (`ram_tgt`) starting at physical offset `0x0000` (via the PicoRV32 supervisor's `L` command).
- Your `rv32i` core is a **bare-metal** CPU whose reset vector starts at `0x0000`, so when you build the fetch unit in Project 1, it will read its very first instruction directly from `0x0000`.
