#!/usr/bin/env python3
"""
Workbench is used to synthesize and route, and to launch the GateMate hardware monitor / debugger.

Wraps Docker/Podman container builds, openFPGALoader flashing, and the Web UI.

Usage:
  python3 wb.py setup                 # Build the toolchain container image
  python3 wb.py build                 # Synthesize & P&R rv32i.v at repo root
  python3 wb.py flash                 # Flash bitstream to GateMate
  python3 wb.py ui [--port PORT]      # Launch the Web Hardware Monitor
"""

import argparse
import os
import platform
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
IMAGE = "gatemate-rv32i-workbench"
DEFAULT_PROJECT = "."


def find_container_runtime() -> str:
    for cmd in ("docker", "podman"):
        if shutil.which(cmd):
            return cmd
    print("Error: Neither 'docker' nor 'podman' was found in PATH.", file=sys.stderr)
    sys.exit(1)


def run(cmd, cwd=ROOT):
    print("+", " ".join(cmd))
    subprocess.check_call(cmd, cwd=cwd)


def cmd_setup(_args):
    rt = find_container_runtime()
    run([rt, "build", "-t", IMAGE, "-f", "Containerfile", "."])


def cmd_firmware(_args):
    rt = find_container_runtime()
    vol = f"{ROOT}:/work"
    run([rt, "run", "--rm", "-v", vol, "-w", "/work/common/firmware", IMAGE, "make", "clean", "all"])


def cmd_build(args):
    rt = find_container_runtime()
    proj = args.project.replace("\\", "/").strip("/")
    workdir = "/work" if proj in ("", ".") else f"/work/{proj}"
    vol = f"{ROOT}:/work"
    run([rt, "run", "--rm", "-v", vol, "-w", workdir, IMAGE,
         "make", f"BOARD_NAME={args.target}", "bitstream"])


def cmd_flash(args):
    bit = os.path.join(ROOT, args.project, "build", "soc_workbench.bin")
    if not os.path.exists(bit):
        print(f"Bitstream not found at {bit}. Run 'python3 wb.py build' first.", file=sys.stderr)
        sys.exit(1)
    loader_args = ["--file-type", "bit", "-b", args.board]
    if args.cable:
        loader_args.extend(["-c", args.cable])
    if args.persist:
        loader_args.append("-f")

    if shutil.which("openFPGALoader"):
        run(["openFPGALoader", *loader_args, bit])
    else:
        sysname = platform.system()
        if sysname == "Linux":
            rt = find_container_runtime()
            rel_bit = os.path.relpath(bit, ROOT).replace("\\", "/")
            run([rt, "run", "--rm", "--privileged", "-v", "/dev/bus/usb:/dev/bus/usb",
                 "-v", f"{ROOT}:/work", "-w", "/work", IMAGE,
                 "openFPGALoader", *loader_args, rel_bit])
        else:
            print(f"Error: 'openFPGALoader' not found in PATH on {sysname}.", file=sys.stderr)
            print("Install openFPGALoader (macOS: brew install openfpgaloader; Windows: OSS CAD Suite / MSYS2).", file=sys.stderr)
            sys.exit(1)


def cmd_ui(args):
    srv = os.path.join(ROOT, "common", "ui", "server.py")
    cmd = [sys.executable, srv, "--http", str(args.http)]
    if args.port:
        cmd.extend(["--port", args.port])
    run(cmd)


def main():
    p = argparse.ArgumentParser(description="GateMate RV32I Workbench CLI")
    sub = p.add_subparsers(dest="command", required=True)

    sub.add_parser("setup", help="Build toolchain container image")
    sub.add_parser("firmware", help="Compile PicoRV32 supervisor firmware")

    pb = sub.add_parser("build", help="Build FPGA bitstream")
    pb.add_argument("project", nargs="?", default=DEFAULT_PROJECT)
    pb.add_argument("--target", default=os.environ.get("WB_TARGET", "gatemate"),
                    help="Board target under boards/ (default: gatemate)")

    pf = sub.add_parser("flash", help="Flash bitstream to GateMate")
    pf.add_argument("project", nargs="?", default=DEFAULT_PROJECT)
    pf.add_argument("--board", default=os.environ.get("GATEMATE_BOARD", "olimex_gatemateevb"),
                    help="openFPGALoader board name (or set GATEMATE_BOARD)")
    pf.add_argument("--cable", default=os.environ.get("GATEMATE_CABLE", ""),
                    help="Optional JTAG cable override (or set GATEMATE_CABLE)")
    pf.add_argument("--persist", action="store_true", help="Write to SPI flash instead of SRAM")

    pu = sub.add_parser("ui", help="Start Web Hardware Monitor")
    pu.add_argument("--port", default="", help="Serial port (auto-detected if omitted)")
    pu.add_argument("--http", type=int, default=8080, help="HTTP port (default 8080)")

    args = p.parse_args()
    {"setup": cmd_setup, "firmware": cmd_firmware, "build": cmd_build, "flash": cmd_flash, "ui": cmd_ui}[args.command](args)


if __name__ == "__main__":
    main()
