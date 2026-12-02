// =============================================================================
// Project 1: Instruction Fetch & Control (NOP and EBREAK)
// =============================================================================
// Your goal in Lab 1 is to implement:
//   1. Minimal instruction decode for NOP (32'h0000_0013) and EBREAK (32'h0010_0073)
//   2. The 4-state Fetch/Execute FSM (S_FETCH -> S_FETCH_WAIT -> S_EXEC -> S_HALTED)
//   3. PC and IR register updates inside the FSM
//
// See README.md ("Lab 1: Build the Fetch & Control FSM") for details and
// how to test your CPU in the hardware monitor.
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
    // FSM States (must match the monitor UI's state table: 0, 1, 2, 4)
    // -------------------------------------------------------------------------
    localparam [3:0] S_FETCH      = 4'd0;
    localparam [3:0] S_FETCH_WAIT = 4'd1;
    localparam [3:0] S_EXEC       = 4'd2;
    // S_MEM_WAIT (4'd3) is reserved for Load instructions in a later project.
    localparam [3:0] S_HALTED     = 4'd4;

    // -------------------------------------------------------------------------
    // CPU Architectural & Control Registers
    // -------------------------------------------------------------------------
    reg [3:0] state = S_FETCH;

    // TODO (Lab 1 - Step 1): Declare your 32-bit PC and IR registers here,
    // initialized to 32'h0000_0000 (and reset them in `if (rst)` below).

    // -------------------------------------------------------------------------
    // Memory Interface (Read-Only instruction fetch in Project 1)
    // -------------------------------------------------------------------------
    assign mem_addr  = 32'd0; // TODO (Lab 1 - Step 1): Drive mem_addr with pc
    assign mem_wdata = 32'd0;
    assign mem_wstrb = 4'b0000;

    // -------------------------------------------------------------------------
    // Instruction Decode (Combinational)
    // -------------------------------------------------------------------------
    // Useful slices from IR:
    //   wire [6:0]  opcode  = ir[6:0];
    //   wire [4:0]  rd      = ir[11:7];
    //   wire [2:0]  funct3  = ir[14:12];
    //   wire [4:0]  rs1     = ir[19:15];
    //   wire [11:0] funct12 = ir[31:20];
    //
    // TODO (Lab 1 - Step 2): Decode NOP (ADDI x0, x0, 0) and EBREAK from ir.
    wire is_nop    = 1'b0; // TODO: 32'h0000_0013 (or check opcode/funct3/rd/rs1/imm)
    wire is_ebreak = 1'b0; // TODO: 32'h0010_0073 (or check opcode/funct3/funct12/rd/rs1)

    // -------------------------------------------------------------------------
    // Control FSM, PC, and IR
    // -------------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst) begin
            state <= S_FETCH;
            // TODO (Lab 1 - Step 1): Reset pc and ir to 32'h0000_0000
        end else if (ce) begin
            case (state)
                // Example State: S_FETCH
                // Once mem_addr is wired to pc, the FPGA BRAM latches mem_addr
                // on this rising clock edge; mem_rdata will appear on the next
                // cycle, so we advance to S_FETCH_WAIT.
                S_FETCH: begin
                    state <= S_FETCH_WAIT;
                end

                // TODO (Lab 1 - Step 3): S_FETCH_WAIT
                // BRAM now outputs the instruction word on mem_rdata.
                //   1. Latch mem_rdata into ir
                //   2. Advance state to S_EXEC
                S_FETCH_WAIT: begin
                    state <= S_FETCH; // TODO: replace with your implementation
                end

                // TODO (Lab 1 - Step 4): S_EXEC
                // ir is now latched and decoded (is_nop / is_ebreak).
                //   - If is_ebreak: transition to S_HALTED (leave pc unchanged)
                //   - Otherwise (NOP, or unrecognized for now):
                //       1. Advance pc <= pc + 32'd4
                //       2. Return state to S_FETCH
                S_EXEC: begin
                    state <= S_HALTED; // TODO: replace with your implementation
                end

                // TODO (Lab 1 - Step 5): S_HALTED
                // Stay in S_HALTED until rst is asserted.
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
    // Capabilities: PC (bit 0) + IR (bit 1) + FSM/Step (bit 2). RegFile (bit 3) is 0.
    assign dbg_caps     = 4'b0111;
    assign dbg_pc       = 32'd0; // TODO (Lab 1 - Step 1): Wire to pc
    assign dbg_ir       = 32'd0; // TODO (Lab 1 - Step 1): Wire to ir
    assign dbg_state    = state;
    assign dbg_halted   = (state == S_HALTED);
    assign inst_done    = ce && (state == S_EXEC);
    assign dbg_reg_data = 32'd0;

endmodule
