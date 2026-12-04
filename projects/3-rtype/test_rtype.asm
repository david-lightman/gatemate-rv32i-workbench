# Project 3 Verification Test (All 10 R-Type Instructions)
# Open in Monitor via: File -> Open... (or drag onto the Assembler box)
# Run to EBREAK, then check each register against the expected hex value.

    li   x1, 15            # 0x0000000F
    li   x2, 6             # 0x00000006

# Arithmetic (ADD, SUB)
    add  x3, x1, x2        # 15 + 6  =  21 -> 0x00000015
    sub  x4, x2, x1        #  6 - 15 =  -9 -> 0xFFFFFFF7

# Bitwise Logic (AND, OR, XOR)
    and  x5, x1, x2        # 0xF & 0x6     -> 0x00000006
    or   x6, x1, x2        # 0xF | 0x6     -> 0x0000000F
    xor  x7, x1, x2        # 0xF ^ 0x6     -> 0x00000009

# Shifts (SLL, SRL vs SRA on negative number -16)
    li   x8, -16           # 0xFFFFFFF0
    li   x9, 2             # shift amount = 2
    sll  x10, x8, x9       # -16 << 2      -> 0xFFFFFFC0 (-64)
    srl  x11, x8, x9       # logical  >> 2 -> 0x3FFFFFFC (0-filled MSBs)
    sra  x12, x8, x9       # arith   >>> 2 -> 0xFFFFFFFC (-4, sign-filled!)

# Signed vs Unsigned Compare (SLT vs SLTU)
    li   x13, -1           # 0xFFFFFFFF (-1 signed / 4,294,967,295 unsigned)
    li   x14, 1            # 0x00000001
    slt  x15, x13, x14     # -1 < 1 (signed)          -> 0x00000001
    sltu x16, x13, x14     # 0xFFFFFFFF < 1 (unsigned)-> 0x00000000

    ebreak
