# Project 4 Self-Check Diagnostic (Kelly Smith style: OP-IMM + LUI + AUIPC)
# Open in Monitor via: File -> Open... (or drag onto the Assembler box)
# Click Run to EBREAK, then check x31 (t6):
#   x31 == 0x00000000 -> ALL 10 INSTRUCTIONS PASSED!
#   x31 != 0x00000000 -> FAIL! Bit N set means test N failed:
#     bit 0: SLTI   bit 1: SLTIU  bit 2: XORI/NOT  bit 3: ORI   bit 4: ANDI
#     bit 5: SLLI   bit 6: SRLI   bit 7: SRAI      bit 8: LUI   bit 9: AUIPC

    li   x31, 0            # x31 = failure bitmask (0 = all pass)

# Test 0 (bit 0): SLTI (signed immediate compare)
    li   x1, -5
    slti x2, x1, 0         # -5 < 0  -> 1
    slti x3, x1, -10       # -5 < -10 -> 0
    xori x30, x2, 1
    or   x30, x30, x3
    sltu x30, x0, x30
    or   x31, x31, x30

# Test 1 (bit 1): SLTIU (sign-extends imm to 32b first! -1 -> 0xFFFFFFFF)
    li    x1, 5
    sltiu x2, x1, -1       # 5 < 0xFFFFFFFF -> 1
    sltiu x3, x1, 5        # 5 < 5 -> 0
    xori  x30, x2, 1
    or    x30, x30, x3
    sltu  x30, x0, x30
    slli  x30, x30, 1
    or    x31, x31, x30

# Test 2 (bit 2): XORI & NOT
    li   x1, 0x0F0
    xori x2, x1, 0x0FF     # 0x00F
    not  x3, x0            # xori x3, x0, -1 -> -1 (0xFFFFFFFF)
    xori x30, x2, 0x00F
    addi x28, x3, 1        # -1 + 1 == 0
    or   x30, x30, x28
    sltu x30, x0, x30
    slli x30, x30, 2
    or   x31, x31, x30

# Test 3 (bit 3): ORI
    li   x1, 0x0A0
    ori  x2, x1, 0x005     # 0x0A5
    xori x30, x2, 0x0A5
    sltu x30, x0, x30
    slli x30, x30, 3
    or   x31, x31, x30

# Test 4 (bit 4): ANDI
    li   x1, 0x15C
    andi x2, x1, 0x0FF     # 0x05C
    xori x30, x2, 0x05C
    sltu x30, x0, x30
    slli x30, x30, 4
    or   x31, x31, x30

# Test 5 (bit 5): SLLI
    li   x1, 3
    slli x2, x1, 4         # 48
    xori x30, x2, 48
    sltu x30, x0, x30
    slli x30, x30, 5
    or   x31, x31, x30

# Test 6 (bit 6): SRLI (0-fill MSBs: -16 >> 2 becomes positive & << 2 == -16)
    li   x1, -16
    srli x2, x1, 2         # 0x3FFFFFFC
    slt  x30, x2, x0       # 1 if wrongly negative
    slli x28, x2, 2        # restore -16
    xor  x28, x28, x1
    or   x30, x30, x28
    sltu x30, x0, x30
    slli x30, x30, 6
    or   x31, x31, x30

# Test 7 (bit 7): SRAI (sign-fill MSBs: -16 >>> 2 == -4)
    srai x2, x1, 2         # -4 (0xFFFFFFFC)
    addi x28, x2, 4        # -4 + 4 == 0
    sltu x30, x0, x28
    slli x30, x30, 7
    or   x31, x31, x30

# Test 8 (bit 8): LUI (full 32-bit LI + upper-20 check)
    lui  x1, 0x00001       # 0x00001000 (4096)
    srli x2, x1, 12        # must be 1
    slli x3, x1, 20        # shift off top 20 bits -> low 12 bits must be 0
    xori x30, x2, 1
    or   x30, x30, x3
    li   x4, 0x12345678    # full 32-bit LI (LUI + ADDI)
    andi x5, x4, 0x7FF     # low 11 bits must be 0x678
    xori x5, x5, 0x678
    or   x30, x30, x5
    sltu x30, x0, x30
    slli x30, x30, 8
    or   x31, x31, x30

# Test 9 (bit 9): AUIPC (must use current PC, so consecutive AUIPCs differ by 4)
    auipc x1, 0
    auipc x2, 0
    sub   x3, x2, x1       # must be 4
    xori  x30, x3, 4
    andi  x4, x1, 3        # PC must be 4-byte aligned
    or    x30, x30, x4
    sltu  x30, x0, x30
    slli  x30, x30, 9
    or    x31, x31, x30

    ebreak
