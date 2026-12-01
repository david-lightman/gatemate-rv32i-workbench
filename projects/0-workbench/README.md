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

## Workbench Architecture (`soc_workbench.v`)

```mermaid
flowchart LR
    UI["Web UI / server.py (USB-C UART 115200)"] <-->|"P, G, S, C, R, H, Z, L, M"| PICO["PicoRV32 Supervisor (firmware.hex)"]

    subgraph FPGA["FPGA Fabric (soc_workbench)"]
        PICO <-->|"Private Bus"| FWRAM["fw_ram (16 KB BRAM)"]
        PICO -->|"CTRL: rst, tgt_ce, bp"| CPU["rv32i target_cpu (Project 0: Blank Socket)"]
        CPU -->|"dbg_pc, dbg_ir, dbg_state, dbg_caps"| PICO

        subgraph DPRAM["ram_tgt: 16 KB Dual-Port BRAM (4096 x 32)"]
            PORTA["Port A (R/W)"]
            PORTB["Port B (Read-Only)"]
        end

        PICO -->|"Write Mux (pic_tgt_we)"| PORTA
        CPU <-->|"tgt_mem_addr, wdata, wstrb, rdata"| PORTA
        PORTB -->|"pic_tgt_rdata (live M inspect)"| PICO
    end
```

### How Dual-Port BRAM (`ram_tgt`) Works
FPGA Block RAMs provide **two independent ports** (`Port A` and `Port B`) into the same 16 KB memory array:
- **Port B (Read-Only for PicoRV32):** Whenever the UI refreshes memory (`M`), PicoRV32 reads `Port B` directly without touching or stalling `Port A`.
- **Port A (Read/Write for `rv32i`):** Normally driven by your `rv32i` CPU. When you click **Assemble & Load** (`L` command), `pic_tgt_we` briefly muxes `Port A` to PicoRV32 so it can write your assembled program into `ram_tgt`.
- **1-Cycle Read Latency:** Because FPGA BRAM is synchronous, driving an address onto `mem_addr` at clock edge `N` returns the 32-bit word on `mem_rdata` at clock edge `N+1`.

## Next Up: Project 1 Target (`rv32i` Fetch + Control)

```mermaid
flowchart TD
    RST["rst / ce (from workbench)"] --> FSM["Control FSM (S_FETCH -> S_FETCH_WAIT -> S_EXEC -> S_HALTED)"]
    FSM -->|"drive mem_addr = PC"| PC["PC Register (Reset = 0x00000000, Next = PC + 4)"]
    PC -->|"mem_addr"| MEM["ram_tgt Port A (1-cycle BRAM read)"]
    MEM -->|"mem_rdata"| IR["IR Register (Latches instruction)"]
    IR -->|"opcode / funct12 check"| DEC["Minimal Decoder (Detects EBREAK 0x00100073)"]
    DEC -->|"if EBREAK: dbg_halted = 1"| FSM
    FSM -->|"inst_done = 1"| WB["Workbench Debug (dbg_caps = 4'b0111)"]
```
