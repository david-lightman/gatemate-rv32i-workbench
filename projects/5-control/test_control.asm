# Project 5 Self-Check Diagnostic (Kelly Smith branching style: BEQ..BGEU, JAL, JALR)
# Open in Monitor via: File -> Open... (or drag onto the Assembler box)
# Click Run to EBREAK, then check x31 (t6):
#   x31 == 0x00000000 -> ALL 10 CONTROL-FLOW TESTS PASSED!
#   x31 != 0x00000000 -> FAIL! x31 holds the exact failing test number (1..10).

    li   x31, 0

# Test 1: BEQ (taken & untaken)
    li   x1, 42
    li   x2, 42
    li   x3, 7
    beq  x1, x3, fail_1    # untaken
    beq  x1, x2, ok_1      # taken
fail_1:
    li   x31, 1
    ebreak
ok_1:

# Test 2: BNE (taken & untaken)
    bne  x1, x2, fail_2    # untaken
    bne  x1, x3, ok_2      # taken
fail_2:
    li   x31, 2
    ebreak
ok_2:

# Test 3: BLT (signed: -1 < 1)
    li   x1, -1
    li   x2, 1
    blt  x2, x1, fail_3    # untaken (1 < -1 is false)
    blt  x1, x2, ok_3      # taken (-1 < 1 is true)
fail_3:
    li   x31, 3
    ebreak
ok_3:

# Test 4: BGE (signed: 1 >= -1, and equal 5 >= 5)
    bge  x1, x2, fail_4    # untaken (-1 >= 1 is false)
    bge  x2, x1, ok_4a     # taken
fail_4:
    li   x31, 4
    ebreak
ok_4a:
    li   x3, 5
    bge  x3, x3, ok_4b     # equal case
    j    fail_4
ok_4b:

# Test 5: BLTU (unsigned: 1 < 0xFFFFFFFF)
    bltu x1, x2, fail_5    # untaken (0xFFFFFFFF < 1 is false)
    bltu x2, x1, ok_5      # taken (1 < 0xFFFFFFFF is true)
fail_5:
    li   x31, 5
    ebreak
ok_5:

# Test 6: BGEU (unsigned: 0xFFFFFFFF >= 1)
    bgeu x2, x1, fail_6    # untaken
    bgeu x1, x2, ok_6      # taken
fail_6:
    li   x31, 6
    ebreak
ok_6:

# Test 7: Backward-branch loop (sum 1..10 = 55)
    li   x1, 1             # i = 1
    li   x2, 11            # limit = 11
    li   x3, 0             # sum = 0
sum_loop:
    add  x3, x3, x1
    addi x1, x1, 1
    blt  x1, x2, sum_loop
    li   x4, 55
    beq  x3, x4, ok_7
    li   x31, 7
    ebreak
ok_7:

# Test 8: JAL + JALR subroutine call & return (ra check)
    li   x10, 20
    jal  x1, add_seven     # x10 becomes 27
    li   x11, 27
    beq  x10, x11, ok_8
    li   x31, 8
    ebreak

add_seven:
    addi x10, x10, 7
    ret                    # jalr x0, 0(x1)

ok_8:
# Test 9: JALR rd == rs1 hazard + bit-0 clearing (jalr x1, 1(x1)!)
    auipc x1, 0            # x1 = PC of this instruction
    addi  x1, x1, 20       # target = PC + 20 (the 'ok_9:' instruction below)
    jalr  x1, 1(x1)        # bit 0 cleared! jumps to ok_9, saves return addr in x1
    li    x31, 9           # skipped if JALR worked
    ebreak
ok_9:
    # Verify x1 now holds (ok_9 - 8), i.e., link saved PC+4 of JALR!
    auipc x2, 0
    sub   x2, x2, x1
    li    x3, 8
    beq   x2, x3, pass
    li    x31, 10
    ebreak

pass:
    li   x31, 0
    ebreak
