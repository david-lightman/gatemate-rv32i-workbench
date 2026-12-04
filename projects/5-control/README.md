# Project 5: Control Flow — Branches (`BEQ`–`BGEU`) & Jumps (`JAL`, `JALR`)

**Goal:** Give our CPU decision-making and subroutines by adding the **6 conditional branches** (`BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`) and the **2 unconditional jumps** (`JAL`, `JALR`)—bringing us to **30 of 40** base RV32I instructions and unlocking `if`/`else`, `for`/`while` loops, and function calls (`call`/`ret`).

---

## Where We Are in the RV32I Build Journey

| Project | Milestone | Instructions Added | Running Total |
| :--- | :--- | :--- | :---: |
| **0 — Workbench** | Blank socket, BRAM, live monitor | — | `0 / 40` |
| **1 — Fetch** | `PC`, `IR`, 4-state FSM, `NOP` | `EBREAK` | `1 / 40` |
| **2 — RegFile** | `x0`–`x31`, sign-extension | `ADDI` | `2 / 40` |
| **3 — R-Type** | Two-register ALU (`rs2`, `funct7`) | `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND` | `12 / 40` |
| **4 — `*I` + U-Type** | Full `OP-IMM` + 20-bit upper immediates | `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI`, `LUI`, `AUIPC` | `22 / 40` |
| **5 — Control Flow** *(this lab)* | Loops, `if`/`else`, subroutines | `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`, `JAL`, `JALR` | **`30 / 40`** |
| **6 — Memory & System** | Data RAM (`LW`/`SW`…), `FENCE`, `ECALL` | `LB`, `LH`, `LW`, `LBU`, `LHU`, `SB`, `SH`, `SW`, `FENCE`, `ECALL` | `40 / 40` |

---

## Architecture & ISA Reference *(Background Reading)*

> [!NOTE]
> The sections below explain **how B-Type, J-Type, and `JALR` work** before you edit any Verilog. The hands-on steps start in **Lab 5** further down.

### 1. Why Are B-Type and J-Type Immediates Scrambled? — *ISA §2.2–§2.3 (pp. 25–27, Fig. 1)*

In every format we have seen so far, `opcode`, `rd`, `funct3`, `rs1`, and `rs2` stay in fixed bit positions—and **bit `31` (`ir[31]`) is always the sign bit**. To keep those fields locked in place while adding branch/jump offsets, RISC-V scrambles the immediate bits slightly:

- **B-Type (`BRANCH`, `opcode = 7'b1100011` / `0x63`):**  
  Encodes a 13-bit signed byte offset (`imm[12:0]`, ±4 KiB) where bit `0` is always `0` (2-byte aligned):
  ```text
  imm_b = { {20{ir[31]}}, ir[7], ir[30:25], ir[11:8], 1'b0 }
  ```
- **J-Type (`JAL`, `opcode = 7'b1101111` / `0x6F`):**  
  Encodes a 21-bit signed byte offset (`imm[20:0]`, ±1 MiB) where bit `0` is always `0`:
  ```text
  imm_j = { {12{ir[31]}}, ir[19:12], ir[20], ir[30:21], 1'b0 }
  ```

### 2. The 6 Conditional Branches (`BRANCH`, `7'b1100011`) — *ISA §2.5.2 (pp. 31–33), Ch. 36 (p. 585)*

A branch compares `rs1_val` and `rs2_val` and **does not write `rd`**:
- **If the condition is true (taken):** `pc <= pc + imm_b`
- **If the condition is false (not taken):** `pc <= pc + 32'd4`

| Mnemonic | `funct3` | Condition | Notes |
| :--- | :---: | :--- | :--- |
| **`BEQ`**  | `3'b000` | `rs1_val == rs2_val` | Branch if Equal (`beqz` = `beq rs, x0`) |
| **`BNE`**  | `3'b001` | `rs1_val != rs2_val` | Branch if Not Equal (`bnez` = `bne rs, x0`) |
| **`BLT`**  | `3'b100` | `$signed(rs1_val) < $signed(rs2_val)` | Signed Less Than |
| **`BGE`**  | `3'b101` | `$signed(rs1_val) >= $signed(rs2_val)` | Signed Greater or Equal |
| **`BLTU`** | `3'b110` | `rs1_val < rs2_val` | Unsigned Less Than |
| **`BGEU`** | `3'b111` | `rs1_val >= rs2_val` | Unsigned Greater or Equal |

*(Note: `funct3 = 3'b010` and `3'b011` are reserved/invalid under `BRANCH` and should halt in `S_HALTED`.)*

### 3. Unconditional Jumps (`JAL` & `JALR`) — *ISA §2.5.1 (pp. 30–31), Ch. 36 (p. 585)*

Both jumps **save the return address (`pc + 32'd4`) into `rd`** (when `rd != 5'd0`) and jump to a new `PC`:

- **`JAL` (Jump and Link, `opcode = 7'b1101111` / `0x6F`):**  
  `regfile[rd] <= pc + 32'd4;` and `pc <= pc + imm_j;`  
  *(Used for `call` / `jal ra, fn` and `j label` = `jal x0, label`.)*
- **`JALR` (Jump and Link Register, `opcode = 7'b1100111` / `0x67`, `funct3 = 3'b000`):**  
  Uses I-Type `imm_i`: computes `target = (rs1_val + imm_i) & ~32'd1` (clearing bit `0` per spec), writes `regfile[rd] <= pc + 32'd4`, and sets `pc <= target`.  
  *(Used for `ret` = `jalr x0, 0(x1)`. Even `jalr x1, 0(x1)` works safely in `S_EXEC` because `jalr_target` uses the pre-write `rs1_val` while `regfile[rd]` updates on the clock edge!)*

> [!IMPORTANT]
> **4-byte alignment (`target[1:0] == 2'b00`):** Since our RV32I core only runs 32-bit instructions (`IALIGN = 32`), any **taken** branch or jump whose target has `target[1] == 1'b1` is misaligned—transition to `S_HALTED` without updating `pc` or `rd`. (An **untaken** branch never traps, even if its offset would have been misaligned.)

---

## Architecture Target for Project 5

```mermaid
flowchart LR
    IR["IR"] -->|"imm_b / imm_j / imm_i"| IMM["Immediate Decoders"]
    RF["RegFile (rs1_val, rs2_val)"] --> CMP["Branch Compare (BEQ..BGEU)"]
    RF -->|"rs1_val + imm_i & ~1"| JALR["JALR Target"]
    PC["PC"] -->|"pc + imm_b / pc + imm_j"| NEXTPC["Next PC Mux"]
    PC -->|"pc + 4 (link & fallthrough)"| NEXTPC
    CMP -->|"branch_taken"| NEXTPC
    JALR --> NEXTPC
    NEXTPC -->|"if target[1]==0"| PC
    PC -->|"pc + 4 -> regfile[rd] (JAL/JALR)"| RF
```

---

## Lab 5: Build Branches & Jumps

Open your evolving [rv32i.v](../../rv32i.v) at the repository root.

#### Worked Example: B/J Immediates + `BRANCH` Compare
Add `imm_b`, `imm_j`, `jalr_target`, and a combinational branch evaluator:

```verilog
wire [31:0] imm_b       = {{20{ir[31]}}, ir[7], ir[30:25], ir[11:8], 1'b0};
wire [31:0] imm_j       = {{12{ir[31]}}, ir[19:12], ir[20], ir[30:21], 1'b0};
wire [31:0] jalr_target = (rs1_val + imm_i) & ~32'd1;

wire is_branch = (opcode == 7'b1100011);
wire is_jal    = (opcode == 7'b1101111);
wire is_jalr   = (opcode == 7'b1100111) && (funct3 == 3'b000);

reg branch_taken;
reg branch_valid;

always @(*) begin
    branch_taken = 1'b0;
    branch_valid = 1'b1;
    case (funct3)
        3'b000: branch_taken = (rs1_val == rs2_val);                      // BEQ
        3'b100: branch_taken = ($signed(rs1_val) < $signed(rs2_val));     // BLT
        // TODO: Add BNE (001), BGE (101), BLTU (110), BGEU (111)
        default: branch_valid = 1'b0;
    endcase
end
```

---

### Homework Part 1 — Implement All 8 Control Instructions in Hardware

1. **Complete `branch_taken` / `branch_valid`** for `BNE`, `BGE`, `BLTU`, and `BGEU` (remembering `$signed(...)` on both sides of `BGE`, and unsigned for `BLTU`/`BGEU`).
2. **Add `is_branch && branch_valid`, `is_jal`, and `is_jalr` to `S_EXEC`:**
   - **`is_branch && branch_valid`:** Compute `next_pc = branch_taken ? (pc + imm_b) : (pc + 32'd4)`. If `branch_taken && next_pc[1]`, go to `S_HALTED`; else `pc <= next_pc; state <= S_FETCH;`.
   - **`is_jal`:** Compute `next_pc = pc + imm_j`. If `next_pc[1]`, go to `S_HALTED`; else write `pc + 32'd4` to `regfile[rd]` (if `rd != 0`), set `pc <= next_pc`, and return to `S_FETCH`.
   - **`is_jalr`:** If `jalr_target[1]`, go to `S_HALTED`; else write `pc + 32'd4` to `regfile[rd]` (if `rd != 0`), set `pc <= jalr_target`, and return to `S_FETCH`.
3. **Build and flash:**
   ```bash
   python3 wb.py build
   python3 wb.py flash
   python3 wb.py ui
   ```

---

### Homework Part 2 — Fibonacci Sequence & Subroutine Challenge (With PASS/FAIL Grade)

Now that your CPU has loops and subroutines, write an assembly program in the monitor that computes **Fibonacci(`10`) = `55` (`0x00000037`)** using a **`for` loop** inside a **subroutine**:

1. **Main program:** Set `x10` (`a0`) = `10`, call your `fib` subroutine with **`jal x1, fib`**, and then verify the returned value in `x10 == 55`:
   - If `x10 == 55`, set `x31 = 0x00000000` (**PASS**) and `EBREAK`.
   - If `x10 != 55`, branch to `fail:` with `x31 = 0x00000001` (**FAIL**) and `EBREAK`.
2. **`fib` subroutine:**
   - Loop `10` times using **`BNE`** or **`BLT`** (`a = 0, b = 1; next = a + b`) and return with **`ret`** (`jalr x0, 0(x1)`).
3. **Full Control-Flow Diagnostic ([test_control.asm](test_control.asm)):**
   - Open [test_control.asm](test_control.asm) via **File ▾ → Open…**, click **Run**, and verify **`x31 == 0x00000000`**!
