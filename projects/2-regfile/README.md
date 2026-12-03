# Project 2: Register File (`x0`–`x31`) & `ADDI`

**Goal:** In Project 1, our CPU learned to fetch 32-bit instructions from BRAM and execute `NOP` and `EBREAK`, but the **`── registers ──`** panel in the monitor still shows **`N/A`**. In Project 2, we add the 32×32-bit RV32I **Register File** (`x0`–`x31`), implement **sign-extension** for 12-bit immediates, and build our first real arithmetic instruction: **`ADDI`**. Once `ADDI` is in place, `NOP`, `LI` (small immediates), and `MV` all work automatically.

---

## Architecture & ISA Reference *(Background Reading)*

> [!NOTE]
> The sections below explain **how the RISC-V spec works** before you write any Verilog. Nothing here asks you to edit code yet—the hands-on steps start in **Lab 2** further down.

### 1. How the RV32I Register File Works — *ISA §2.1 (pp. 23–24)*

In Project 1, our CPU only had two internal registers: `PC` and `IR`. Real programs also need fast scratchpad variables inside the CPU. In RV32I, that scratchpad is a **Register File** made of **32 integer registers (`x0`–`x31`)**, each **32 bits** wide (`XLEN = 32`).

One register—**`x0` (`zero`)**—has a special rule in the RISC-V ISA:
- **Reading `x0` always returns `0`.**
- **Writing to `x0` does nothing** (the value is silently thrown away).

Because `x0` is permanently zero, our Verilog register file only needs actual flip-flop storage for **`x1` through `x31`**. In hardware terms, that means:
- `regs[1:31]` holds 31 thirty-two-bit registers (saving 32 unused flip-flops for `x0`).
- Any read checks whether the register index is `0` first—returning `32'd0` for `x0`, or `regs[idx]` for `x1`–`x31`.
- Any write checks `rd != 5'd0` before updating `regs[rd]`.
- On hardware reset (`rst`), clearing `regs[1]`–`regs[31]` to `0` keeps the monitor UI clean and predictable.

### 2. `ADDI rd, rs1, imm` — *ISA §2.4.1 (p. 28) & Ch. 36 (p. 585)*

`ADDI` uses the exact same I-Type layout we saw for `NOP`, except `rd`, `rs1`, and `imm[11:0]` are now general inputs and outputs:

```text
 31                20 19     15 14    12 11     7 6        0
+--------------------+---------+--------+--------+----------+
|     imm[11:0]      |   rs1   | funct3 |   rd   |  opcode  |
+--------------------+---------+--------+--------+----------+
          12              5         3        5         7
        offset           src      ADDI     dest     OP-IMM
                                 (000)            (0010011)
```

- **Operation:** $\text{rd} = \text{rs1} + \text{sign\_extend}(\text{imm}[11:0])$
- **Overflow (*§2.4 / §2.4.1*):** RV32I integer math never traps on overflow—it simply keeps the low 32 bits (wraparound modulo $2^{32}$), which Verilog's `+` operator does natively.
- **`NOP`, `HINT`s, `LI`, and `MV` (*§2.4.3 p. 29, §2.9 pp. 37–38*):** You do **not** need a separate `is_nop` decoder! Because `NOP` is `ADDI x0, x0, 0` and `x0` ignores writes, `ADDI` handles `NOP`, all `ADDI x0, rs1, imm` HINTs, **`LI rd, imm`** (`ADDI rd, x0, imm`), and **`MV rd, rs1`** (`ADDI rd, rs1, 0`) automatically.

#### Why Do We Need Sign Extension? (*ISA §2.3, Fig. 1, pp. 26–27*)

Our CPU registers are **32 bits wide**, so in two's-complement math, `-3` in a 32-bit register is:
```text
1111 1111 1111 1111 1111 1111 1111 1101   (0xFFFF_FFFD = -3)
```
When you add `10 + (-3)` in 32 bits (`0x0000_000A + 0xFFFF_FFFD`), the carry wraps off the top of bit 31 and leaves `0x0000_0007` (`7`).

Inside an `ADDI` instruction, though, `opcode`, `rd`, `funct3`, and `rs1` already take up 20 of the 32 bits—leaving only **12 bits** for the constant (`-2048` to `+2047`). In 12-bit two's-complement, `-3` is:
```text
1111 1111 1101   (0xFFD = -3 in 12 bits)
```

If the CPU simply filled the missing 20 upper bits with `0`s instead of `1`s, `0xFFD` would turn into `0x0000_0FFD` (**`+4093`**), and `addi x2, x1, -3` would compute `10 + 4093 = 4103` instead of `7`!

In two's-complement binary, the **leftmost bit** tells you the sign (`0` for positive/zero, `1` for negative):
- `+5` in 12 bits starts with `0` (`0000_0000_0101`) → copying `0` into the upper 20 bits keeps it **`+5`** in 32 bits.
- `-3` in 12 bits starts with `1` (`1111_1111_1101`) → copying `1` into the upper 20 bits keeps it **`-3`** in 32 bits (`0xFFFF_FFFD`).

Copying that leftmost sign bit (`ir[31]`) into all 20 upper bits is **sign extension**—it preserves the exact signed value when widening a 12-bit immediate to 32 bits.

> [!NOTE]
> **`ADDI` still does full 32-bit math** (`32-bit rs1 + sign_extend(12-bit imm) → 32-bit rd`)—if `x1` holds `0x1234_5678`, `addi x1, x1, 1` gives `0x1234_5679`. Only the inline constant is limited to 12 bits (`-2048` to `+2047`); full 32-bit constants are built in a later lab by pairing **`LUI`** (top 20 bits) with **`ADDI`** (bottom 12 bits).

### 3. When Is It Safe to Write `rd`?

Because `ir` was latched from BRAM at the end of `S_FETCH_WAIT`, `ir` is completely stable throughout **`S_EXEC`**. Combinational decode, `rs1_val` lookup, and `rs1_val + imm_i` all settle before the `S_EXEC` clock edge—so writing `regs[rd]` on `posedge clk` inside `S_EXEC` (gated by `else if (ce)`) is safe even when `rs1 == rd` (e.g., `addi x1, x1, 1`).

---

## Architecture Target for Project 2

```mermaid
flowchart LR
    PC["PC (mem_addr)"] --> MEM["ram_tgt Port A"]
    MEM -->|"mem_rdata (S_FETCH_WAIT)"| IR["IR"]
    IR -->|"ir[19:15] = rs1"| RF["RegFile (regs[1:31], x0=0)"]
    IR -->|"ir[31:20]"| SEXT["Sign-Extend ({{20{ir[31]}}, ir[31:20]})"]
    RF -->|"rs1_val"| ADD["ALU Adder (+)"]
    SEXT -->|"imm_i"| ADD
    ADD -->|"S_EXEC: if rd != 0"| RF
    IR -->|"opcode / funct3"| FSM["Control FSM"]
    RF -->|"dbg_reg_idx -> dbg_reg_data"| WB["Workbench Monitor (dbg_caps = 4'b1111)"]
```

---

## Lab 2: Build the Register File & `ADDI`

Open your evolving [rv32i.v](../../rv32i.v) at the repository root (keeping your Lab 1 fetch loop, `PC`, `IR`, `EBREAK`, and comments intact).

#### Sign-Extension Helper
Add this combinational wire in your decode section:
```verilog
wire [31:0] imm_i = {{20{ir[31]}}, ir[31:20]};
```
`{20{ir[31]}}` copies the sign bit (`ir[31]`) 20 times and concatenates it with the 12 immediate bits `ir[31:20]`.

#### What You Add to `../../rv32i.v`

1. **Step 1 — Create the Register File (`regs[1:31]`), reset it, and wire `rs1_val`:**
   - In Verilog, an array of 31 thirty-two-bit registers (indices `1` through `31`) plus a loop variable `i` is declared alongside `pc` and `ir` like this:
     ```verilog
     reg [31:0] regs [1:31];
     integer i;
     ```
   - Inside `if (rst)` in your `always @(posedge clk)` block, clear all 31 registers to `0` using a `for` loop:
     ```verilog
     for (i = 1; i < 32; i = i + 1)
         regs[i] <= 32'd0;
     ```
   - Outside the `always` block (in combinational logic), read `rs1` using Verilog's ternary operator (`condition ? if_true : if_false`) so `x0` always evaluates to `0` without ever indexing `regs[0]`:
     ```verilog
     wire [31:0] rs1_val = (rs1 == 5'd0) ? 32'd0 : regs[rs1];
     ```
2. **Step 2 — Decode `ADDI` (`is_addi`):**
   - Replace `is_nop` with `is_addi` (since `NOP` is just `ADDI x0, x0, 0`):
     ```verilog
     wire is_addi = (opcode == 7'b0010011) && (funct3 == 3'b000);
     ```
3. **Step 3 — Execute `ADDI` in `S_EXEC`:**
   - Replace your `is_nop:` branch in `S_EXEC` with `is_addi:`:
     ```verilog
     is_addi: begin
         if (rd != 5'd0)
             regs[rd] <= rs1_val + imm_i;
         pc    <= pc + 32'd4;
         state <= S_FETCH;
     end
     ```
4. **Step 4 — Enable the Monitor's Register Panel:**
   - Change `dbg_caps` from `4'b0111` to `4'b1111` (bit `[3]` turns on `x0`–`x31` in the web UI).
   - Using the same `? :` pattern from Step 1, replace `assign dbg_reg_data = 32'd0;` with a read from `regs[dbg_reg_idx]` that returns `32'd0` when `dbg_reg_idx == 5'd0`.

---

### How to Build, Flash, and Verify in the Monitor

From `gatemate-rv32i-workbench/`:

```bash
python3 wb.py build
python3 wb.py flash
python3 wb.py ui
```

Once the web monitor opens (`http://127.0.0.1:8080`):

1. Confirm **`── registers ──`** now shows **`00000000`** for `x0`–`x31` instead of `N/A`.
2. Load this test program and click **Assemble & Load**:
   ```asm
   li   x1, 10        # addi x1, x0, 10  -> x1 = 0x0000000A
   addi x2, x1, -3    # test sign-ext    -> x2 = 0x00000007
   addi x0, x1, 99    # test x0 guard    -> x0 must stay 0x00000000!
   mv   x3, x2        # addi x3, x2, 0   -> x3 = 0x00000007
   ebreak
   ```
3. **Step** through each instruction (or click **Run**) and verify:
   - `x0` (`zero`) stays **`0x00000000`** even after `addi x0, x1, 99`
   - `x1` (`ra`) = **`0x0000000A`**
   - `x2` (`sp`) = **`0x00000007`**
   - `x3` (`gp`) = **`0x00000007`**
   - `STATE` = **`S_HALTED`** at `EBREAK` (`PC = 0x00000010`)
4. Click **Reset** and verify `x1`–`x3` clear back to `0x00000000`.

---

### Homework: Write Your Own Program

So far your CPU implements **`ADDI`**, **`NOP`**, and **`EBREAK`** (which also gives you **`LI`** and **`MV`** for 12-bit immediates).

Without copying the smoke test above, write and assemble a small RV32I program in the monitor that:
1. Loads **`42`** into `x1` (`0x0000002A`)
2. Copies `x1` into `x2`
3. Subtracts **`15`** from `x2` using a negative immediate so `x2` contains **`27`** (`0x0000001B`)
4. Leaves `x3` equal to **`x1 + 8`** (`50`, or `0x00000032`) without touching `x1`
5. Tries to write **`99`** into `x0` and confirms `x0` stays **`0x00000000`**, then halts with `EBREAK`

*(Bonus: Watch `IR` as you step through your `LI` and `MV` lines—you'll see the assembler encoded both as `ADDI` instructions with `opcode = 0x13`!)*
