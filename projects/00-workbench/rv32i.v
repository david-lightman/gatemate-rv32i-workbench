`timescale 1ns / 1ps

//
// Project 0: Blank RV32I CPU Socket
//
// No CPU logic is implemented here yet. All capability bits (dbg_caps) are 0,
// so the RV32I Workbench monitor honestly reports N/A for PC, IR, FSM, and
// x0-x31 while proving that the FPGA, USB-C link, and 16 KB BRAM work.
//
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

    assign dbg_caps     = 4'b0000; // Nothing built yet -> monitor shows N/A
    assign mem_addr     = 32'd0;
    assign mem_wdata    = 32'd0;
    assign mem_wstrb    = 4'b0000;
    assign dbg_pc       = 32'd0;
    assign dbg_ir       = 32'd0;
    assign dbg_state    = 4'd0;
    assign dbg_halted   = 1'b0;
    assign inst_done    = 1'b0;
    assign dbg_reg_data = 32'd0;

endmodule
