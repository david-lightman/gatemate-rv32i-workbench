# gatemate-rv32i-workbench

Build and debug your own **RV32I RISC-V CPU** from scratch on the **Olimex GateMateA1-EVB** FPGA, supervised live by **PicoRV32** over USB-C.

Instead of flying blind with a logic analyzer, a PicoRV32 instance is deployed in parallel, to act as an on-chip hardware debugger which lets you single-step clock cycles, single-step instructions, set hardware breakpoints, inspect registers (`x0–x31`), and load code live into 16 KB Dual-Port Block RAM from a local web monitor.

Containers are used to keep the environment -somewhat- clean; however, the the toolchain may be deployed locally as well.

Project-0 sets up a bootstrap environment using a "workbench" python script. The intent here, is to alleviate the pain of Weendoze make/shell pain. Of note: on weendoze, `python` is likely invoked with `py` and `openFPGALoader` may need the Zadig WinUSB drivers for DirtyJTAG. **SELinux** may complain about permissions for the mount (and other things?!)... 

---

## Prerequisites (Cross-Platform)

You need **Python 3**, **Docker** (or **Podman**), and **`openFPGALoader`** (for flashing over USB-C):

### macOS
```bash
brew install --cask docker   # or: brew install podman
brew install openfpgaloader
```

### Linux (Ubuntu / Debian)
```bash
sudo apt install docker.io openfpgaloader python3
# Add udev rules for DirtyJTAG / GateMate if flashing without sudo
```

### Windows
1. Install **Docker Desktop** (or Podman Desktop) and **Python 3**.
2. Install **`pyserial`** for USB-C UART access:
   ```powershell
   pip install -r common/ui/requirements.txt
   ```
3. Install **`openFPGALoader`** (from the [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build/releases) Windows release) and add its `bin/` folder to your `PATH`.

---

## Quickstart (Project 0: Workbench Bootstrap)

1. **Build the toolchain container once** (includes Yosys, `nextpnr-himbaechel`, `gmpack`, and `riscv64-unknown-elf-gcc`):
   ```bash
   python3 wb.py setup
   ```
2. **Build & flash Project 0** (plug your GateMate in via USB-C):
   ```bash
   python3 wb.py build projects/00-workbench
   python3 wb.py flash projects/00-workbench
   ```
3. **Launch the Web Hardware Monitor:**
   ```bash
   python3 wb.py ui
   ```
   Open **http://127.0.0.1:8080** and follow [`projects/00-workbench/README.md`](projects/00-workbench/README.md).

---

## Phased Roadmap

| Phase | Folder | What You Build |
| :--- | :--- | :--- |
| **Project 0** | `projects/00-workbench/` | Lab tools: Supervisor, Web Monitor, Dual-Port BRAM, `FETCH` + `NOP` + `EBREAK` |
| **Project 1** | `projects/01-alu/` *(upcoming)* | `ADDI`, `LUI`, `AUIPC`, and register/immediate ALU (`ADD..SRA`) |
| **Project 2** | `projects/02-control/` *(upcoming)* | Branches (`BEQ..BGEU`) and Jumps (`JAL`, `JALR`) |
| **Project 3** | `projects/03-memory/` *(upcoming)* | Loads & Stores (`LB/LH/LW`, `SB/SH/SW`) |
| **Project 4** | `projects/04-c-firmware/` *(upcoming)* | Run compiled C programs on your own RV32I silicon |
