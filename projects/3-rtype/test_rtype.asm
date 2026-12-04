# Project 3 Self-Check Diagnostic (Kelly Smith style, no branches required)
# Open in Monitor via: File -> Open... (or drag onto the Assembler box)
# Click Run to EBREAK, then check x31 (t6):
#   x31 == 0x00000000 -> ALL 10 INSTRUCTIONS PASSED!
#   x31 != 0x00000000 -> FAIL! Bit N set means test N failed:
#     bit 0: ADD   bit 1: SUB   bit 2: AND   bit 3: OR    bit 4: XOR
#     bit 5: SLL   bit 6: SRL   bit 7: SRA   bit 8: SLT   bit 9: SLTU

    li   x31, 0            # x31 = failure bitmask (0 = all pass)
    li   x1, 15            # 0x0000000F
    li   x2, 6             # 0x00000006

# Test 0 (bit 0): ADD
    add  x3, x1, x2        # expect 21 (0x00000015)
    li   x28, 21
    xor  x30, x3, x28
    sltu x30, x0, x30
    or   x31, x31, x30

# Test 1 (bit 1): SUB
    sub  x4, x2, x1        # expect -9 (0xFFFFFFF7)
    li   x28, -9
    xor  x30, x4, x28
    sltu x30, x0, x30
    li   x29, 1
    sll  x30, x30, x29
    or   x31, x31, x30

# Test 2 (bit 2): AND
    and  x5, x1, x2        # expect 6 (0x00000006)
    li   x28, 6
    xor  x30, x5, x28
    sltu x30, x0, x30
    li   x29, 2
    sll  x30, x30, x29
    or   x31, x31, x30

# Test 3 (bit 3): OR
    or   x6, x1, x2        # expect 15 (0x0000000F)
    li   x28, 15
    xor  x30, x6, x28
    sltu x30, x0, x30
    li   x29, 3
    sll  x30, x30, x29
    or   x31, x31, x30

# Test 4 (bit 4): XOR
    xor  x7, x1, x2        # expect 9 (0x00000009)
    li   x28, 9
    xor  x30, x7, x28
    sltu x30, x0, x30
    li   x29, 4
    sll  x30, x30, x29
    or   x31, x31, x30

# Test 5 (bit 5): SLL
    li   x8, -16           # 0xFFFFFFF0
    li   x9, 2             # shift amount = 2
    sll  x10, x8, x9       # expect -64 (0xFFFFFFC0)
    li   x28, -64
    xor  x30, x10, x28
    sltu x30, x0, x30
    li   x29, 5
    sll  x30, x30, x29
    or   x31, x31, x30

# Test 6 (bit 6): SRL (must 0-fill MSBs, so -16 >> 2 becomes positive & << 2 == -16)
    srl  x11, x8, x9       # expect 0x3FFFFFFC (positive!)
    slt  x30, x11, x0      # 1 if wrongly negative
    sll  x28, x11, x9      # shifting back left 2 must restore -16
    xor  x28, x28, x8
    sltu x28, x0, x28
    or   x30, x30, x28
    li   x29, 6
    sll  x30, x30, x29
    or   x31, x31, x30

# Test 7 (bit 7): SRA (must sign-fill MSBs, so -16 >>> 2 == -4)
    sra  x12, x8, x9       # expect -4 (0xFFFFFFFC)
    li   x28, -4
    xor  x30, x12, x28
    sltu x30, x0, x30
    li   x29, 7
    sll  x30, x30, x29
    or   x31, x31, x30

# Test 8 (bit 8): SLT (signed: -1 < 1 == 1)
    li   x13, -1           # 0xFFFFFFFF
    li   x14, 1            # 0x00000001
    slt  x15, x13, x14     # expect 1
    li   x28, 1
    xor  x30, x15, x28
    sltu x30, x0, x30
    li   x29, 8
    sll  x30, x30, x29
    or   x31, x31, x30

# Test 9 (bit 9): SLTU (unsigned: 0xFFFFFFFF < 1 == 0)
    sltu x16, x13, x14     # expect 0
    sltu x30, x0, x16
    li   x29, 9
    sll  x30, x30, x29
    or   x31, x31, x30

    ebreak
