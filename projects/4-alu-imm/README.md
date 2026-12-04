# Project 4: Immediate ALU (`*I`) & Upper Immediates (`LUI`, `AUIPC`)

**Goal:** Complete the entire RV32I integer ALU by adding the remaining 8 **`OP-IMM`** (`*I`) instructions (`SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI`) plus the two **U-Type** upper-immediate instructions (**`LUI`** and **`AUIPC`**)—bringing our CPU past the halfway mark (**22 of 40** base RV32I instructions) and unlocking full 32-bit constants (`li x1, 0x12345678`).

---

## Where We Are in the RV32I Build Journey

The base **RV32I** ISA contains **40 unique instructions** (*ISA Ch. 2, p. 23*). Here is how our CPU grows from a blank socket to a complete RV32I core:

| Project | Milestone | Instructions Added | Running Total |
| :--- | :--- | :--- | :---: |
| **0 — Workbench** | Blank socket, BRAM, live monitor | — | `0 / 40` |
| **1 — Fetch** | `PC`, `IR`, 4-state FSM, `NOP` | `EBREAK` | `1 / 40` |
| **2 — RegFile** | `x0`–`x31`, sign-extension | `ADDI` | `2 / 40` |
| **3 — R-Type** | Two-register ALU (`rs2`, `funct7`) | `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND` | `12 / 40` |
| **4 — `*I` + U-Type** *(this lab)* | Full `OP-IMM` + 20-bit upper immediates | `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI`, `LUI`, `AUIPC` | **`22 / 40`** |
| **5 — Control Flow** | Loops, `if`/`else`, function calls | `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`, `JAL`, `JALR` | `30 / 40` |
| **6 — Memory & System** | Data RAM (`LW`/`SW`…), `FENCE`, `ECALL` | `LB`, `LH`, `LW`, `LBU`, `LHU`, `SB`, `SH`, `SW`, `FENCE`, `ECALL` | **`40 / 40`** |

---

## Architecture & ISA Reference *(Background Reading)*

> [!NOTE]
> The sections below explain **how `*I` and U-Type instructions work** before you edit any Verilog. The hands-on steps start in **Lab 4** further down.

### 1. Revisiting `*I` (Immediate) Instructions — *ISA §2.4.1 (pp. 27–28)*

Every instruction ending in **`I`** (`ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI`) belongs to the **`OP-IMM`** family (`opcode = 7'b0010011`, `0x13`).
- **`*I` means "Immediate":** Instead of reading a second register (`rs2`), the second input is a **literal constant baked directly inside the instruction bits**, so the CPU has it *immediately* upon fetch and executes the operation in **one instruction**.
- **12-bit signed limit (and why `LUI` exists):** Because `opcode`, `rd`, `funct3`, and `rs1` use 20 of the 32 instruction bits, `*I` math/logic/compare instructions carry a **12-bit signed constant** (`-2048` to `+2047`), sign-extended to 32 bits (`imm_i = {{20{ir[31]}}, ir[31:20]}`).
  - *Important spec detail (`SLTIU`):* Even though `SLTIU` performs an **unsigned** comparison (`rs1_val < imm_i`), the 12-bit immediate is **still sign-extended to 32 bits first** before being treated as unsigned!
- **5-bit immediate shifts (`SLLI`, `SRLI`, `SRAI`):** Since a 32-bit register can only shift by `0..31`, the shift amount (`shamt`) lives in `ir[24:20]` (`5` bits), and the upper 7 bits `ir[31:25]` (`funct7`) act as the sub-opcode—where **`ir[25]` must be `0`** in RV32I (`ir[25] == 1` is reserved for 64-bit RV64I).
- **Free pseudoinstructions unlocked:** `NOT rd, rs` (`XORI rd, rs, -1`) and `SEQZ rd, rs` (`SLTIU rd, rs, 1`).

| Mnemonic | `ir[31:25]` | `funct3` | Operation |
| :--- | :---: | :---: | :--- |
| **`ADDI`** *(Project 2)* | *(part of `imm[11:0]`)* | `3'b000` | `rd = rs1 + imm_i` |
| **`SLTI`** | *(part of `imm[11:0]`)* | `3'b010` | `rd = ($signed(rs1) < $signed(imm_i)) ? 1 : 0` |
| **`SLTIU`** | *(part of `imm[11:0]`)* | `3'b011` | `rd = (rs1 < imm_i) ? 1 : 0` |
| **`XORI`** | *(part of `imm[11:0]`)* | `3'b100` | `rd = rs1 ^ imm_i` |
| **`ORI`** | *(part of `imm[11:0]`)* | `3'b110` | `rd = rs1 \| imm_i` |
| **`ANDI`** | *(part of `imm[11:0]`)* | `3'b111` | `rd = rs1 & imm_i` |
| **`SLLI`** | `7'b0000000` | `3'b001` | `rd = rs1 << shamt` (`shamt = ir[24:20]`) |
| **`SRLI`** | `7'b0000000` | `3'b101` | `rd = rs1 >> shamt` |
| **`SRAI`** | `7'b0100000` | `3'b101` | `rd = $signed(rs1) >>> shamt` |

### 2. U-Type Upper Immediates (`LUI` & `AUIPC`) — *ISA §2.2 (p. 25), §2.4.1 (p. 28)*

To load or compute **32-bit constants** without waiting on memory, RISC-V uses the **U-Type** format—dropping `rs1` and `funct3` to fit a **20-bit immediate** for bits `[31:12]`:

```text
 31                                   12 11     7 6        0
+---------------------------------------+--------+----------+
|              imm[31:12]               |   rd   |  opcode  |
+---------------------------------------+--------+----------+
                   20                        5         7
             upper 20 bits                 dest    LUI / AUIPC
```

- **`LUI` (Load Upper Immediate, `opcode = 7'b0110111` / `0x37`):** Places `{ir[31:12], 12'd0}` into `rd` (top 20 bits set, bottom 12 bits zero). Pair `LUI` + `ADDI` and **`li x1, 0x12345678`** works for any 32-bit number!
- **`AUIPC` (Add Upper Immediate to PC, `opcode = 7'b0010111` / `0x17`):** Adds `{ir[31:12], 12'd0}` to the **`PC` of the `AUIPC` instruction itself** (before `PC + 4`) and writes the result to `rd`. Used for position-independent code.

---

## Architecture Target for Project 4

```mermaid
flowchart LR
    IR["IR"] -->|"ir[31:20] -> imm_i"| SEXT["Sign-Extend (12b -> 32b)"]
    IR -->|"ir[31:12] -> imm_u"| UEXT["{ir[31:12], 12'd0}"]
    RF["RegFile (rs1_val)"] --> ALU["OP-IMM & U-Type ALU"]
    SEXT -->|"imm_i"| ALU
    IR -->|"ir[24:20] = shamt"| ALU
    UEXT -->|"imm_u"| ALU
    PC["PC"] -->|"AUIPC: pc + imm_u"| ALU
    ALU -->|"alu_res -> regfile[rd]"| RF
```

---

## Lab 4: Build Full `OP-IMM` + `LUI` & `AUIPC`

Open your evolving [rv32i.v](../../rv32i.v) at the repository root.

#### Worked Example: Decoding `OP-IMM` (`7'b0010011`) + `imm_u`
Notice how `OP-IMM` mirrors your Project 3 `always @(*)` R-Type ALU—with `imm_i` instead of `rs2_val`, and `funct7` checked on shifts (`SLLI`/`SRLI`/`SRAI`):

```verilog
wire [31:0] imm_u    = {ir[31:12], 12'd0};
wire [4:0]  shamt    = ir[24:20];
wire        is_opimm = (opcode == 7'b0010011);
wire        is_lui   = (opcode == 7'b0110111);
wire        is_auipc = (opcode == 7'b0010111);

reg [31:0] opimm_res;
reg        opimm_valid;

always @(*) begin
    opimm_res   = 32'd0;
    opimm_valid = 1'b1;
    case (funct3)
        3'b000: opimm_res = rs1_val + imm_i; // ADDI
        3'b101: begin                        // SRLI / SRAI
            if (funct7 == 7'b0000000)      opimm_res = rs1_val >> shamt;
            else if (funct7 == 7'b0100000) opimm_res = $signed(rs1_val) >>> shamt;
            else                           opimm_valid = 1'b0;
        end
        // TODO: Add SLTI, SLTIU, XORI, ORI, ANDI, and SLLI (check funct7 == 7'b0000000!)
        default: opimm_valid = 1'b0;
    endcase
end
```

---

### Homework Part 1 — Implement All 10 Instructions in Hardware

1. **Replace `is_addi`** with `is_opimm` + the `always @(*)` block above, completing `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, and `SLLI` (checking `funct7 == 7'b0000000` on `SLLI`).
2. **Add `LUI` and `AUIPC`** to `S_EXEC` in `case (1'b1)`:
   - `is_lui`: write `imm_u` to `regfile[rd]` (if `rd != 5'd0`), advance `pc <= pc + 32'd4`, return to `S_FETCH`.
   - `is_auipc`: write `pc + imm_u` to `regfile[rd]` (if `rd != 5'd0`), advance `pc <= pc + 32'd4`, return to `S_FETCH`.
3. **Build and flash:**
   ```bash
   python3 wb.py build
   python3 wb.py flash
   python3 wb.py ui
   ```

---

### Homework Part 2 — Secret Message XOR Cipher Challenge (With Final PASS/FAIL Grade)

You are building a hardware stream-cipher decoder for a ground-station telemetry packet. Using **only `LI` (now 32-bit!), `*I` instructions, `LUI`/`AUIPC`, R-Type, and `EBREAK`**, write a program in the monitor that:

1. **Loads a full 32-bit key** into `x1`: **`0xCAFE_BABE`** (watch the assembler split this into **`LUI` + `ADDI`** in Memory!).
2. **Loads a 32-bit scrambled word** into `x2`: **`0xDEAD_BEEF`** (using `LI`).
3. **Decrypts & Masks:**
   - XOR `x1` and `x2` to get the raw decoded word `x3 = 0x1453_0451`.
   - Extract the low byte (`x3 & 0xFF` using **`ANDI`**) into `x4` (`0x51` = ASCII `'Q'`).
   - Extract the top nibble of the key (`0xCAFE_BABE >> 28` using **`SRLI`**) into `x5` (`0x0C`).
   - Bitwise invert `x5` (`NOT` / **`XORI x6, x5, -1`**) into `x6` (`0xFFFF_FFF3` = `-13`).
4. **Unsigned-vs-Signed Trap Check (`SLTIU`):**
   - Run `sltiu x7, x4, -1` (since `-1` sign-extends to `0xFFFF_FFFF`, `0x51 < 0xFFFF_FFFF` must produce **`x7 = 1`**).
5. **Final PASS/FAIL Grade (`x31`):**
   - Grade `x4 == 0x51`, `x5 == 0x0C`, `x6 == -13`, and `x7 == 1` into `x31` (`0x00000000` = **PASS**, non-zero = **FAIL**).
6. **Full 10-Instruction Diagnostic ([test_alu_imm.asm](test_alu_imm.asm)):**
   - Open [test_alu_imm.asm](test_alu_imm.asm) via **File ▾ → Open…**, click **Run**, and verify **`x31 == 0x00000000`**!
