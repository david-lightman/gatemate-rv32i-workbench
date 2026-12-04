# Project 3: R-Type Instructions (`ADD`, `SUB`, Logic, Shifts & Comparisons)

**Goal:** In Project 2, our CPU gained a 32×32 Register File and `ADDI`, allowing math between a register and a 12-bit constant. In Project 3, we add **R-Type (Register-to-Register)** instructions so the CPU can combine **two registers** (`rs1` and `rs2`) to perform addition, subtraction, bitwise logic, shifts, and signed/unsigned comparisons.

---

## Architecture & ISA Reference *(Background Reading)*

> [!NOTE]
> The sections below explain **how R-Type instructions work** before you edit any Verilog. The hands-on steps start in **Lab 3** further down.

### 1. What Is an R-Type Instruction? — *ISA §2.2 (p. 25) & §2.4.2 (p. 29)*

"R-Type" stands for **Register-to-Register**. Instead of baking a 12-bit immediate into the instruction, an R-Type instruction reads **two** 32-bit registers (`rs1` and `rs2`), computes an ALU operation on them, and writes the 32-bit result into `rd`.

Because there is no 12-bit immediate, bits `31:20` are split into two fields—a second source register **`rs2`** and a 7-bit sub-opcode **`funct7`**:

```text
 31       25 24     20 19     15 14    12 11     7 6        0
+-----------+---------+---------+--------+--------+----------+
|  funct7   |   rs2   |   rs1   | funct3 |   rd   |  opcode  |
+-----------+---------+---------+--------+--------+----------+
      7          5         5         3        5         7
  0000000 /     src2      src1      op      dest       OP
  0100000                                           (0110011)
```

Notice how `opcode` (`ir[6:0]`), `rd` (`ir[11:7]`), `funct3` (`ir[14:12]`), and `rs1` (`ir[19:15]`) stay in the **exact same bit positions** as I-Type instructions. Only two new fields appear:
- **`rs2` (`ir[24:20]`, 5 bits):** Second source register select (`x0`–`x31`).
- **`funct7` (`ir[31:25]`, 7 bits):** Extra operation selector. Since `funct3` only has 8 combinations (`000`–`111`), `funct7` lets RISC-V fit 10 instructions under the single `OP` opcode (`7'b0110011`)—separating `ADD` from `SUB` and `SRL` from `SRA`.

> [!IMPORTANT]
> **Check all 7 bits of `funct7`, not just bit `ir[30]`:** Other RISC-V extensions (like `MUL`/`DIV` in the M-extension) share `opcode = 7'b0110011` with `funct7 = 7'b0000001`. Checking the full `funct7` (`7'b0000000` or `7'b0100000`) ensures unimplemented extensions halt cleanly as illegal instructions instead of running as `ADD`.

---

### 2. New Concepts & Terms Explained

1. **Logical vs. Arithmetic Right Shift (`SRL` vs. `SRA`)**
   - **Logical right shift (`SRL` — Shift Right Logical):** Shifts bits right and fills the empty bits on the left with **`0`**. Use this for unsigned bitfields.
   - **Arithmetic right shift (`SRA` — Shift Right Arithmetic):** Shifts bits right and copies the **sign bit (`rs1_val[31]`)** into the empty bits on the left, preserving negative numbers when dividing by powers of 2.
   - **Concrete example** (shown in 8 bits for `-8` = `1111_1000` shifted right by `1`):
     ```text
     SRL (logical):     1111_1000  >> 1  =  0111_1100   (+124 — lost the negative sign)
     SRA (arithmetic):  1111_1000 >>> 1  =  1111_1100   (-4   — kept the sign: -8 / 2 = -4)
     ```
     *(For positive numbers starting with `0`, both fill `0`s on the left and give the same result.)*
   - In Verilog, `>>>` only performs an arithmetic shift when the left operand is **signed**: `$signed(rs1_val) >>> rs2_val[4:0]`.

2. **5-Bit Shift Amount (`rs2_val[4:0]`)**
   - A register is 32 bits wide, so shifting by 32 or more bits would wipe out the entire word. `SLL`, `SRL`, and `SRA` therefore use only the **lowest 5 bits** of `rs2` (`0` to `31`) and ignore `rs2_val[31:5]`.

3. **Signed vs. Unsigned Comparison (`SLT` vs. `SLTU`)**
   - Both write `32'd1` into `rd` if `rs1 < rs2`, and `32'd0` otherwise—the difference is how bit `31` is interpreted:
     - **`SLT` (Set Less Than, signed):** Treats `0xFFFF_FFFF` as **`-1`**, so `-1 < 1` evaluates to **`1`**. In Verilog, **both** sides must be marked `$signed(...)`: `$signed(rs1_val) < $signed(rs2_val)`.
     - **`SLTU` (Set Less Than Unsigned):** Treats `0xFFFF_FFFF` as **`4,294,967,295`**, so `0xFFFF_FFFF < 1` evaluates to **`0`**.

4. **Wraparound Overflow (`ADD` / `SUB`)**
   - Just like `ADDI`, `ADD` and `SUB` ignore integer overflow and keep the low 32 bits (modulo $2^{32}$), which Verilog `+` and `-` do natively.

---

### 3. Complete RV32I R-Type Encoding Table (*ISA Ch. 36, pp. 585–586*)

All 10 instructions use **`opcode = 7'b0110011`** (`0x33`):

| Mnemonic | `funct7` (`ir[31:25]`) | `funct3` (`ir[14:12]`) | Operation |
| :--- | :---: | :---: | :--- |
| **`ADD`**  | `7'b0000000` | `3'b000` | `rd = rs1 + rs2` |
| **`SUB`**  | `7'b0100000` | `3'b000` | `rd = rs1 - rs2` |
| **`SLL`**  | `7'b0000000` | `3'b001` | `rd = rs1 << rs2[4:0]` |
| **`SLT`**  | `7'b0000000` | `3'b010` | `rd = ($signed(rs1) < $signed(rs2)) ? 1 : 0` |
| **`SLTU`** | `7'b0000000` | `3'b011` | `rd = (rs1 < rs2) ? 1 : 0` |
| **`XOR`**  | `7'b0000000` | `3'b100` | `rd = rs1 ^ rs2` |
| **`SRL`**  | `7'b0000000` | `3'b101` | `rd = rs1 >> rs2[4:0]` |
| **`SRA`**  | `7'b0100000` | `3'b101` | `rd = $signed(rs1) >>> rs2[4:0]` |
| **`OR`**   | `7'b0000000` | `3'b110` | `rd = rs1 \| rs2` |
| **`AND`**  | `7'b0000000` | `3'b111` | `rd = rs1 & rs2` |

---

## Architecture Target for Project 3

```mermaid
flowchart LR
    IR["IR"] -->|"ir[19:15] = rs1"| RF["RegFile (regfile[1:31], x0=0)"]
    IR -->|"ir[24:20] = rs2"| RF
    IR -->|"ir[31:20] -> imm_i"| SEXT["Sign-Extend"]
    RF -->|"rs1_val"| ALU["R-Type + ADDI ALU"]
    RF -->|"rs2_val"| ALU
    SEXT -->|"imm_i"| ALU
    IR -->|"opcode / funct3 / funct7"| CTRL["Control FSM (S_EXEC)"]
    ALU -->|"alu_res -> regfile[rd] (if rd != 0)"| RF
    RF -->|"dbg_reg_idx -> dbg_reg_data"| WB["Workbench Monitor"]
```

---

## Lab 3: Build the R-Type ALU

Open your evolving [rv32i.v](../../rv32i.v) at the repository root. You keep all of your Project 1 and Project 2 code and comments intact, and add three pieces:

#### Worked Example: Decoding & Computing `ADD` and `SRA`
Add `rs2`, `funct7`, `rs2_val`, and a combinational ALU `always @(*)` block in your decode section:

```verilog
wire [4:0] rs2    = ir[24:20];
wire [6:0] funct7 = ir[31:25];
wire       is_op  = (opcode == 7'b0110011);

wire [31:0] rs2_val = (rs2 == 5'd0) ? 32'd0 : regfile[rs2];

reg [31:0] rtype_res;
reg        rtype_valid;

always @(*) begin
    rtype_res   = 32'd0;
    rtype_valid = 1'b1;
    case ({funct7, funct3})
        {7'b0000000, 3'b000}: rtype_res = rs1_val + rs2_val;                    // ADD
        {7'b0100000, 3'b101}: rtype_res = $signed(rs1_val) >>> rs2_val[4:0];    // SRA
        // TODO: Add SUB, SLL, SLT, SLTU, XOR, SRL, OR, AND here
        default:              rtype_valid = 1'b0;
    endcase
end
```
*(Notice how `rtype_valid` defaults to `1'b0` for unknown `{funct7, funct3}` pairs—we use that in `S_EXEC` so illegal encodings halt instead of corrupting registers.)*

---

### Homework Part 1 — Implement All 10 R-Type Instructions in Hardware

1. **Add `rs2`, `funct7`, `is_op`, and `rs2_val`** to [rv32i.v](../../rv32i.v) (remembering the `x0 == 0` guard on `rs2_val`).
2. **Complete the `case ({funct7, funct3})` block** for all 10 R-Type instructions (`ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND`).
   - Double-check `$signed(...)` on **both** operands of `SLT`, and `rs2_val[4:0]` on all three shifts.
3. **Wire `is_op && rtype_valid` into `S_EXEC`:**
   ```verilog
   (is_op && rtype_valid): begin
       if (rd != 5'd0)
           regfile[rd] <= rtype_res;
       pc    <= pc + 32'd4;
       state <= S_FETCH;
   end
   ```
4. **Build and flash:**
   ```bash
   python3 wb.py build
   python3 wb.py flash
   python3 wb.py ui
   ```

---

### Homework Part 2 — Spacecraft Telemetry Challenge (With Final PASS/FAIL Grade)

You are writing flight-computer telemetry math for a tiny weather satellite—and your RV32I core doesn't have a `MUL` or `DIV` instruction yet! Using only `ADDI`/`LI`, your new R-Type instructions, and `EBREAK`, write an assembly program in the monitor that solves all four tasks:

1. **Multiply Without `MUL` (Verify `SLL` + `ADD`):**
   - Load a raw sensor reading `x1 = 12` (`12 °C`).
   - Compute **`x3 = 5 * x1`** (`60`, or `0x0000003C`) by shifting left by `2` (`x1 << 2` = `4 * x1`) and adding `x1` (`(x1 << 2) + x1`).
2. **Signed Calibration Divide (Verify `SRA`):**
   - Load a negative calibration offset `x4 = -32` (`0xFFFFFFE0`).
   - Divide it by `4` using **`SRA`** (`x4 >>> 2`) into `x5` so `x5 = -8` (`0xFFFFFFF8`).
3. **Pack a 16-Bit Telemetry Word (Verify `SLL` + `AND` + `OR`):**
   - Given `sensor_id` `x6 = 0x0A` and `reading` `x7 = 0x15C` (with an extra noisy bit `0x100`!), mask `x7` down to 8 bits (`x7 & 0xFF` → `0x5C`), shift `x6` left by `8` (`0x0A00`), and `OR` them into `x8 = 0x0A5C` (`2652` in decimal, fits in `addi`? Note `0x0A5C = 2652`, so check `x8 >> 8 == 0x0A` and `x8 & 0xFF == 0x5C`!).
4. **Freeze-Alarm Flag (Verify `SLT` vs. `SLTU`):**
   - Check whether `x5` (`-8`) is below freezing (`< 0`) using `slt x9, x5, x0` (expect `x9 = 1`).
5. **Step & Inspect Memory:**
   - Click **Assemble & Load** and inspect the **Memory** panel: confirm R-Type words start with **`33`** (even `rd`) or **`B3`** (odd `rd`), `ADDI` words start with **`13`**/`93`, and `EBREAK` is `73 00 10 00`.
   - **Step** through the first few instructions to watch `PC`, `IR`, and `── registers ──` update live.
6. **Final PASS/FAIL Grade (`x31`):**
   - Add a self-check at the bottom of your program using `XOR` + `SLTU` + `OR` into `x31` (`x31 = 0` at start; check `x3 == 60`, `x5 == -8`, `(x8 >> 8) == 0x0A`, `x9 == 1`) before `EBREAK`:
     - **`x31 == 0x00000000` → PASS**
     - **`x31 != 0x00000000` → FAIL**
   - Then run the full 10-instruction Kelly-Smith diagnostic ([test_rtype.asm](test_rtype.asm)) via **File ▾ → Open…** and verify **`x31 == 0x00000000`**!
