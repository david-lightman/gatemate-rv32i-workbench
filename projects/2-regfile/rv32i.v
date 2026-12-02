// =============================================================================
// Project 2: Register File (x0-x31) & ADDI
// =============================================================================
// Baseline from Project 1:
//   - PC, IR, and 4-state Fetch/Execute FSM (S_FETCH -> S_FETCH_WAIT -> S_EXEC)
//   - EBREAK (32'h0010_0073) halts in S_HALTED; illegal instructions halt
//
// Your goal in Lab 2 is to implement:
//   1. 31x32-bit Register File (regs[1:31]) with x0 hardwired to 0
//   2. Sign-extended 12-bit I-type immediate (imm_i)
//   3. ADDI decode & execution (which also handles NOP, LI, MV, and HINTs)
//   4. Live register inspection via dbg_caps = 4'b1111 and dbg_reg_data
//
// See README.md ("Lab 2: Build the Register File & ADDI") for details.
// =============================================================================

module rv32i (
    input  wire        clk,
    input  wire        rst,
    input  wire        ce,

    output wire [31:0] mem_addr,
    output wire [31:0] mem_wdata,
    output wire [3:0]  mem_wstrb,
    input  wire [31:0] mem_rdata,

    // Capability bits: [0]=PC, [1]=IR, [2]=FSM/Step, [3]=RegFile (x0-x31)
    output wire [3:0]  dbg_caps,
    output wire [31:0] dbg_pc,
    output wire [31:0] dbg_ir,
    output wire [3:0]  dbg_state,
    output wire        dbg_halted,
    output wire        inst_done,
    input  wire [4:0]  dbg_reg_idx,
    output wire [31:0] dbg_reg_data
);

    // -------------------------------------------------------------------------
    // FSM States
    // -------------------------------------------------------------------------
    localparam [3:0] S_FETCH      = 4'd0;
    localparam [3:0] S_FETCH_WAIT = 4'd1;
    localparam [3:0] S_EXEC       = 4'd2;
    // S_MEM_WAIT (4'd3) is reserved for Load instructions in a later project.
    localparam [3:0] S_HALTED     = 4'd4;

    // -------------------------------------------------------------------------
    // CPU Architectural & Control Registers
    // -------------------------------------------------------------------------
    reg [3:0]  state = S_FETCH;
    reg [31:0] pc    = 32'h0000_0000;
    reg [31:0] ir    = 32'h0000_0000;

    // TODO (Lab 2 - Step 1): Declare the 31 general-purpose registers x1..x31.
    // (x0 is hardwired to 0, so we don't allocate flip-flops for regs[0].)
    // reg [31:0] regs [1:31];
    integer i;

    // -------------------------------------------------------------------------
    // Memory Interface (Read-Only instruction fetch in Project 2)
    // -------------------------------------------------------------------------
    assign mem_addr  = pc;
    assign mem_wdata = 32'd0;
    assign mem_wstrb = 4'b0000;

    // -------------------------------------------------------------------------
    // Instruction Decode & Immediate Sign-Extension (Combinational)
    // -------------------------------------------------------------------------
    wire [6:0] opcode = ir[6:0];
    wire [4:0] rd     = ir[11:7];
    wire [2:0] funct3 = ir[14:12];
    wire [4:0] rs1    = ir[19:15];

    // Example (Lab 2): Sign-extend the 12-bit I-type immediate (ISA §2.3, Fig. 1).
    // Replicating ir[31] 20 times turns 12-bit two's-complement into 32-bit.
    wire [31:0] imm_i = {{20{ir[31]}}, ir[31:20]};

    // TODO (Lab 2 - Step 2): Decode ADDI (opcode = OP-IMM, funct3 = 3'b000).
    // Note: ADDI also covers NOP (ADDI x0, x0, 0), LI, MV, and ADDI HINTs.
    wire is_addi   = 1'b0; // TODO: replace with (opcode == ...) && (funct3 == ...)
    wire is_ebreak = (ir == 32'h0010_0073);

    // -------------------------------------------------------------------------
    // Register File Read Ports (Combinational, x0 hardwired to 0)
    // -------------------------------------------------------------------------
    // TODO (Lab 2 - Step 1): Read regs[rs1], returning 32'd0 when rs1 == 5'd0.
    wire [31:0] rs1_val = 32'd0; // TODO: (rs1 == 5'd0) ? 32'd0 : regs[rs1];

    // -------------------------------------------------------------------------
    // Control FSM, PC, IR, and Register Writeback
    // -------------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst) begin
            state <= S_FETCH;
            pc    <= 32'h0000_0000;
            ir    <= 32'h0000_0000;
            // TODO (Lab 2 - Step 1): Clear regs[1]..regs[31] to 32'd0 in a for loop.
        end else if (ce) begin
            case (state)
                S_FETCH: begin
                    state <= S_FETCH_WAIT;
                end

                S_FETCH_WAIT: begin
                    ir    <= mem_rdata;
                    state <= S_EXEC;
                end

                S_EXEC: begin
                    case (1'b1)
                        is_ebreak: begin
                            state <= S_HALTED;
                        end

                        // TODO (Lab 2 - Step 3): Execute ADDI
                        //   1. If rd != 5'd0, write (rs1_val + imm_i) into regs[rd]
                        //   2. Advance pc <= pc + 32'd4
                        //   3. Return state <= S_FETCH
                        is_addi: begin
                            pc    <= pc + 32'd4;
                            state <= S_FETCH;
                        end

                        default: begin
                            state <= S_HALTED;
                        end
                    endcase
                end

                S_HALTED: begin
                    state <= S_HALTED;
                end

                default: begin
                    state <= S_FETCH;
                end
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // Workbench Debug Outputs
    // -------------------------------------------------------------------------
    // TODO (Lab 2 - Step 4): Flip dbg_caps[3] to 1 (4'b1111) and wire
    // dbg_reg_data to regs[dbg_reg_idx] (returning 32'd0 when dbg_reg_idx == 0).
    assign dbg_caps     = 4'b0111; // TODO: change to 4'b1111
    assign dbg_pc       = pc;
    assign dbg_ir       = ir;
    assign dbg_state    = state;
    assign dbg_halted   = (state == S_HALTED);
    assign inst_done    = ce && (state == S_EXEC);
    assign dbg_reg_data = 32'd0;   // TODO: (dbg_reg_idx == 5'd0) ? 32'd0 : regs[dbg_reg_idx];

endmodule
