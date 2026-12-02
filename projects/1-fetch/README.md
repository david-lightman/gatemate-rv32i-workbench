# Project 1: Instruction Fetch & Control (`NOP` and `EBREAK`)

**Goal:** Project 0 set up the workbench footprint for what will become our `rv32i` CPU. The first step in our design is to implement hardware support for our first two RISC-V instructions: `NOP` (ISA §2.4.3) and `EBREAK` (ISA §2.8). To run them, our CPU needs a way to pull 32-bit instructions out of memory—so we will build an instruction-fetch unit (`PC`, `IR`, and a small fetch-control FSM) connected to **Port A** of the FPGA's dual-ported BRAM, while the supervisor monitor continues inspecting that same memory live over **Port B**.

---

## RV32I Instruction Formats: Where Do the Fields Live?

Before looking at a single instruction, two natural questions come up:
1. **How many instruction types (formats) are there?**
2. **How do I know where `opcode`, `rd`, `funct3`, `rs1`, and `imm` sit in the 32 bits?**

In base **RV32I** (ISA §2.2–§2.3), there are **4 core instruction formats** (**R**, **I**, **S**, **U**) plus **2 immediate-encoding variants** (**B** from S, and **J** from U)—**6 formats total**.

Here is the trick that makes RISC-V hardware clean: **the core fields never move.** Whenever an instruction uses `opcode`, `rd`, `funct3`, `rs1`, or `rs2`, they are locked into the exact same bit slices across every format:

| Format | `31..25` | `24..20` | `19..15` | `14..12` | `11..7` | `6..0` | Used For |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **R** | `funct7` | `rs2` | `rs1` | `funct3` | `rd` | `opcode` | Register-to-register ALU (`ADD`, `SUB`, …) |
| **I** | `imm[11:0]` (`31..20`) | | `rs1` | `funct3` | `rd` | `opcode` | Immediate ALU (`ADDI`), Loads, `EBREAK` |
| **S** | `imm[11:5]` | `rs2` | `rs1` | `funct3` | `imm[4:0]` | `opcode` | Stores (`SW`, `SH`, `SB`) |
| **B** | `imm[12\|10:5]` | `rs2` | `rs1` | `funct3` | `imm[4:1\|11]` | `opcode` | Branches (`BEQ`, `BNE`, …) |
| **U** | `imm[31:12]` (`31..12`) | | | | `rd` | `opcode` | Upper immediates (`LUI`, `AUIPC`) |
| **J** | `imm[20\|10:1\|11\|19:12]` (`31..12`) | | | | `rd` | `opcode` | Unconditional jump (`JAL`) |

Because those slices stay fixed (`opcode = ir[6:0]`, `rd = ir[11:7]`, `funct3 = ir[14:12]`, `rs1 = ir[19:15]`), your Verilog decoder can wire those bit slices straight out of the Instruction Register (`IR`) before it even knows which instruction it is looking at.

---

## What Each Field Means (I-Type)

Both instructions we are building in Project 1—`NOP` and `EBREAK`—use the **I-Type** format. Think of an instruction as a sentence telling the CPU: *"Do **this** operation (`opcode` + `funct3`), using **this** input (`rs1` + `imm`), and put the answer **here** (`rd`)."*

1. **`opcode` (7 bits — `ir[6:0]`): The instruction family**
   - Broad category of what the CPU is being asked to do.
   - `OP-IMM` (`0010011`) means *"do an ALU operation using one register and a constant number."*
   - `SYSTEM` (`1110011`) means *"control/privilege/debug operation"*—which is where our next instruction, **`EBREAK`**, lives.
2. **`funct3` (3 bits — `ir[14:12]`): The specific operation inside that family**
   - One `opcode` covers several related instructions, so `funct3` picks which one (3 bits = 8 choices). Inside `OP-IMM`, `000` selects **`ADDI`** (Add Immediate).
3. **`rs1` (5 bits — `ir[19:15]`): Register Source 1 (input)**
   - RV32I has 32 general-purpose registers (`x0`–`x31`), so it takes 5 bits ($2^5 = 32$) to pick one. `rs1` is the register the CPU **reads** from.
4. **`rd` (5 bits — `ir[11:7]`): Register Destination (output)**
   - Also 5 bits (`x0`–`x31`). `rd` is the register where the CPU **writes** the result.
5. **`imm[11:0]` (12 bits — `ir[31:20]`): Immediate (constant baked into the instruction)**
   - A literal number stored directly inside the instruction bits so the CPU does not need to fetch it from RAM or another register.

---

## How to Read RISC-V Instruction Bit Diagrams

Every base RV32I instruction is **32 bits wide**, drawn from bit **`31`** (MSB, on the left) down to bit **`0`** (LSB, on the right)—matching Verilog's `ir[31:0]` numbering.

Underneath the boxes in the [RISC-V Unprivileged ISA (`v20260120`)](https://docs.riscv.org/reference/isa/v20260120/index.html):
1. **Top label under each box** = the **bit width** of that field (always summing to `32`).
2. **Bottom label under each box** = the **required value or mnemonic** for that instruction (numeric values for `opcode`, `funct3`, and `funct12` live in **Chapter 36: RV32/64G Instruction Set Listings**).

### Instruction 1: `NOP` (ISA §2.4.3, p. 29 & Ch. 36, p. 585)

> *"The `NOP` instruction does not change any architecturally visible state, except for advancing the `pc` and incrementing any applicable performance counters. `NOP` is encoded as `ADDI x0, x0, 0`."* — RISC-V Unprivileged ISA §2.4.3

```text
 31                20 19     15 14    12 11     7 6        0
+--------------------+---------+--------+--------+----------+
|     imm[11:0]      |   rs1   | funct3 |   rd   |  opcode  |
+--------------------+---------+--------+--------+----------+
          12              5         3        5         7
          0               0       ADDI       0      OP-IMM
```

Why does `ADDI x0, x0, 0` act as a no-op? In RISC-V, **`ADDI rd, rs1, imm`** computes `rd = rs1 + imm`, and register **`x0`** is hardwired to always read `0` and discard any write. So `x0 = x0 + 0` changes nothing except advancing `PC` by `4`:

| Field | `imm[11:0]` | `rs1` | `funct3` | `rd` | `opcode` |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Verilog Slice** | `ir[31:20]` | `ir[19:15]` | `ir[14:12]` | `ir[11:7]` | `ir[6:0]` |
| **Width** | `12` | `5` | `3` | `5` | `7` |
| **ISA Value** | `0` | `0` (`x0`) | `ADDI` (`000`) | `0` (`x0`) | `OP-IMM` (`0010011`) |

Concatenate left-to-right:
```text
0000_0000_0000  00000  000  00000  0010011  =  32'h0000_0013
```

> [!NOTE]
> **Looking up `NOP` in Chapter 36:** `NOP` does **not** have its own row in Chapter 36's instruction table. Because §2.4.3 defines `NOP` as `ADDI x0, x0, 0`, look up **`ADDI`** (p. 585) to find `funct3 = 000` and `opcode = 0010011` (`OP-IMM`). By contrast, `EBREAK` has its own row on p. 586.

### Instruction 2: `EBREAK` (ISA §2.8, p. 36 & Ch. 36, p. 586)

Our second instruction, **`EBREAK`**, stops execution and signals a debugger breakpoint. It uses the same I-Type box boundaries under the `SYSTEM` opcode. Since `EBREAK` does not read or write registers, `rs1 = 0`, `rd = 0`, `funct3 = 000`, and the 12-bit `imm[11:0]` slot is reused as `funct12 = 1` to distinguish `EBREAK` from `ECALL` (`0`):

```text
 31                20 19     15 14    12 11     7 6        0
+--------------------+---------+--------+--------+----------+
|      funct12       |   rs1   | funct3 |   rd   |  opcode  |
+--------------------+---------+--------+--------+----------+
          12              5         3        5         7
     000000000001         0       PRIV       0      SYSTEM
```

| Field | `funct12` | `rs1` | `funct3` | `rd` | `opcode` |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Verilog Slice** | `ir[31:20]` | `ir[19:15]` | `ir[14:12]` | `ir[11:7]` | `ir[6:0]` |
| **Width** | `12` | `5` | `3` | `5` | `7` |
| **ISA Value** | `000000000001` | `0` (`x0`) | `PRIV` (`000`) | `0` (`x0`) | `SYSTEM` (`1110011`) |

Concatenate left-to-right:
```text
0000_0000_0001  00000  000  00000  1110011  =  32'h0010_0073
```

### Three ISA Fundamentals to Notice
1. **Little-endian in RAM, big-bit-first in diagrams:** In the Memory panel you see `13 00 00 00` for `NOP` because byte `0` (`0x13`) sits at the lowest byte address, while `mem_rdata[31:0]` gives you `32'h00000013` directly.
2. **Fixed register & opcode positions:** `opcode` (`ir[6:0]`), `rd` (`ir[11:7]`), `funct3` (`ir[14:12]`), and `rs1` (`ir[19:15]`) stay in the same bit slices across RV32I formats—so your decoder stays simple as we add more instructions later.
3. **32-bit instructions end in `2'b11`:** Every standard 32-bit RV32I instruction has `ir[1:0] == 2'b11` (ISA §1.5), which is why `32'h00000000` in uninitialized RAM is guaranteed to be illegal.

---

## Architecture Target for Project 1

```mermaid
flowchart TD
    RST["rst / ce (from workbench)"] --> FSM["Control FSM (S_FETCH -> S_FETCH_WAIT -> S_EXEC -> S_HALTED)"]
    FSM -->|"drive mem_addr = PC"| PC["PC Register (Reset = 0x00000000, Next = PC + 4)"]
    PC -->|"mem_addr"| MEM["ram_tgt Port A (1-cycle BRAM read)"]
    MEM -->|"mem_rdata"| IR["IR Register (Latches instruction)"]
    IR -->|"decode opcode/funct3/funct12"| DEC["Minimal Decoder (NOP vs EBREAK)"]
    DEC -->|"EBREAK: dbg_halted = 1"| FSM
    DEC -->|"NOP: PC <= PC + 4"| PC
    FSM -->|"inst_done = 1"| WB["Workbench Debug (dbg_caps = 4'b0111)"]
```

---

## Lab 1: Build the Fetch & Control FSM

Open [rv32i.v](../../rv32i.v) at the repository root. This is your single evolving CPU module—`soc_workbench.v` already wires `clk`, `rst`, `ce`, `mem_addr`, `mem_rdata`, and the debug outputs to it.

### Why Does the FSM Have These States? (ISA vs. Microarchitecture)

None of the FSM states are defined by the RISC-V ISA.
- **The ISA** only defines *what* each instruction does (`NOP` advances `PC` by `4`; `EBREAK` raises a breakpoint).
- **Microarchitecture** is *how* you implement that behavior in hardware—and it is completely up to you.

Our states come from one physical constraint of the FPGA's **Block RAM (`ram_tgt`)**: **BRAM reads are synchronous and take 1 clock cycle.** Putting `PC` on `mem_addr` during cycle 1 means `mem_rdata` does not hold the instruction until cycle 2. That gives a 4-state loop:

```mermaid
stateDiagram-v2
    [*] --> S_FETCH : rst (pc = 0x00000000)
    S_FETCH --> S_FETCH_WAIT : BRAM latches mem_addr = pc
    S_FETCH_WAIT --> S_EXEC : ir <= mem_rdata
    S_EXEC --> S_FETCH : NOP (pc <= pc + 4, inst_done = 1)
    S_EXEC --> S_HALTED : EBREAK (dbg_halted = 1)
    S_HALTED --> S_FETCH : rst
```

*(The monitor UI maps `dbg_state` numbers `0..4` to `S_FETCH`, `S_FETCH_WAIT`, `S_EXEC`, `S_MEM_WAIT`, and `S_HALTED`. We leave `S_MEM_WAIT = 4'd3` unused until we add Load instructions in a later chapter.)*

---

### Your Tasks in `rv32i.v`

#### Example (Already Implemented): `S_FETCH`
In `rv32i.v`, `S_FETCH` waits one rising `clk` edge (while `ce` is high) for BRAM to latch `mem_addr`, then moves to `S_FETCH_WAIT`:

```verilog
S_FETCH: begin
    state <= S_FETCH_WAIT;
end
```

#### What You Implement in `../../rv32i.v`
Follow these 5 steps in [rv32i.v](../../rv32i.v) (and flip `dbg_caps` from `4'b0000` to `4'b0111` so PC, IR, and FSM/Step go live in the monitor):

1. **Step 1 — Create and wire `PC` and `IR`:**
   - **What is `PC`?** The **Program Counter** is a 32-bit register that holds the byte address of the instruction currently being fetched (`0x00000000`, `0x00000004`, `0x00000008`, …—stepping by `4` because each RV32I instruction is 4 bytes wide). Wiring **`mem_addr = pc`** is how the CPU tells the FPGA's BRAM *which* memory address to read during `S_FETCH`.
   - **What is `IR`?** The **Instruction Register** is a 32-bit holding register that captures `mem_rdata` once BRAM responds in `S_FETCH_WAIT`, keeping the instruction bits steady while `S_EXEC` decodes and runs them.
   - In `rv32i.v`:
     - Declare `reg [31:0] pc = 32'h0000_0000;` and `reg [31:0] ir = 32'h0000_0000;`.
     - Reset both to `32'h0000_0000` inside `if (rst)`.
     - Wire `mem_addr = pc;`, `dbg_pc = pc;`, and `dbg_ir = ir;`.
2. **Step 2 — Decode `NOP` and `EBREAK` (`is_nop`, `is_ebreak`):**
   - Look in the **Instruction Decode (Combinational)** section of `rv32i.v` (outside `always @(posedge clk)`). Decoding uses `wire`s so that as soon as `ir` is latched, `is_nop` and `is_ebreak` update immediately before the next clock edge.
   - **Where does `32'h0000_0013` (often shortened to `32'h13`) come from?**  
     Take the 32 bits from the `NOP` ISA diagram (`imm=0, rs1=0, funct3=000, rd=0, opcode=0010011`) and group them into 4-bit hex nibbles from left to right:
     ```text
     0000 0000 0000 0000 0000 0000 0001 0011
       0    0    0    0    0    0    1    3   -->  32'h0000_0013  (same as 32'h13)
     ```
     *(In Verilog, `32'h` means "32-bit hexadecimal", `7'b` means "7-bit binary", and `5'd` means "5-bit decimal". Underscores like `_` are just visual separators.)*
   - Doing the same nibble grouping for `EBREAK` (`funct12=1, rs1=0, funct3=000, rd=0, opcode=1110011`) gives:
     ```text
     0000 0000 0001 0000 0000 0000 0111 0011
       0    0    1    0    0    0    7    3   -->  32'h0010_0073
     ```
   - **How to test `ir` in Verilog (two ways):**
     - *Option A — Whole-instruction match (quickest for `NOP` and `EBREAK`):*
       ```verilog
       wire is_nop = (ir == 32'h0000_0013);
       ```
     - *Option B — Slice-by-slice match (what we'll use in later labs when `rd`, `rs1`, and `imm` vary):*  
       Remember `opcode` (`ir[6:0]`) is the 7-bit instruction-family ID (`7'b0010011` = `OP-IMM`, `7'b1110011` = `SYSTEM`). Uncomment the slice `wire`s in `rv32i.v` and test each field:
       ```verilog
       wire [6:0]  opcode  = ir[6:0];
       wire [4:0]  rd      = ir[11:7];
       wire [2:0]  funct3  = ir[14:12];
       wire [4:0]  rs1     = ir[19:15];
       wire [11:0] funct12 = ir[31:20];

       wire is_nop = (opcode  == 7'b0010011) && // OP-IMM
                     (funct3  == 3'b000)     && // ADDI
                     (rd      == 5'd0)       && // x0
                     (rs1     == 5'd0)       && // x0
                     (funct12 == 12'd0);        // imm = 0
       ```
   - Using either Option A or Option B as your guide, write `is_ebreak` right below `is_nop`!
3. **Step 3 — `S_FETCH_WAIT`:**
   - BRAM now has the instruction on `mem_rdata`. Latch `ir <= mem_rdata;` and advance `state <= S_EXEC;`.
4. **Step 4 — `S_EXEC`:**
   - If `is_ebreak`, transition `state <= S_HALTED;` and leave `pc` pointing at the `EBREAK` instruction.
   - Otherwise (`is_nop`), advance `pc <= pc + 32'd4;` and return `state <= S_FETCH;`.
5. **Step 5 — `S_HALTED`:**
   - Keep `state <= S_HALTED;` so the CPU stays halted until `rst` is asserted.

---

### How to Build, Flash, and Verify in the Monitor

From `gatemate-rv32i-workbench/`:

```bash
python3 wb.py build
python3 wb.py flash
python3 wb.py ui
```

Once the web monitor opens (`http://127.0.0.1:8080`):

1. **Load the test program:** In the Assembler box, enter:
   ```asm
   nop
   nop
   ebreak
   ```
   Click **Assemble & Load**. You should see `13 00 00 00  13 00 00 00  73 00 10 00` in Memory starting at `0x0000`, with `PC = 0x00000000` and `STATE = S_FETCH`.
2. **Watch the BRAM fetch pipeline with `Cycle`:**
   - Click **Cycle** once → `STATE` changes to **`S_FETCH_WAIT`** (`PC` is still `0x00000000`).
   - Click **Cycle** again → `STATE` changes to **`S_EXEC`** and **`IR`** updates to **`0x00000013`** (`NOP`).
   - Click **Cycle** a third time → `PC` advances to **`0x00000004`** and `STATE` returns to **`S_FETCH`**.
3. **Execute whole instructions with `Step`:**
   - Click **Step** once → runs one full fetch-execute loop on the second `nop`; `PC` advances to **`0x00000008`** and `STATE` is **`S_FETCH`**.
4. **Hit `EBREAK` with `Run` (or `Step`):**
   - Click **Run** (or **Step**) → the CPU fetches `0x00100073`, halts, and displays **`S_HALTED`** with `PC = 0x00000008` and `IR = 0x00100073`.
5. **Reset (`Z`):** Click **Reset** and confirm `PC` returns to `0x00000000` and `STATE` returns to `S_FETCH`.
