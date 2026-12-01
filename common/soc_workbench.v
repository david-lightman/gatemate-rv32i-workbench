`timescale 1ns / 1ps

`include "picorv32.v"
`include "rv32i.v"

`ifndef FW_HEX
`define FW_HEX "firmware/firmware.hex"
`endif

//
// Dual-CPU Learning SoC for Olimex GateMateA1-EVB (Rev C)
// - Supervisor: PicoRV32 (RV32I) @ 10 MHz + USB-C UART
// - Target:     RV32I core + 16 KB Dual-Port BRAM
//
module soc_workbench (
    input  wire clk,      // 10 MHz oscillator (IO_SB_A8)
    input  wire btn,      // Active-low button (IO_SB_B7)
    output wire led,      // Active-low LED    (IO_SB_B6)
    output wire uart_tx,  // USB-C UART TX     (IO_SA_B6)
    input  wire uart_rx   // USB-C UART RX     (IO_SA_A6)
);

    // -------------------------------------------------------------------------
    // Power-on Reset Generator
    // -------------------------------------------------------------------------
    reg [3:0] reset_cnt = 4'd0;
    wire resetn = &reset_cnt;

    always @(posedge clk) begin
        if (!resetn)
            reset_cnt <= reset_cnt + 4'd1;
    end

    // -------------------------------------------------------------------------
    // PicoRV32 Supervisor CPU
    // -------------------------------------------------------------------------
    wire        mem_valid;
    wire        mem_instr;
    reg         mem_ready = 1'b0;
    wire [31:0] mem_addr;
    wire [31:0] mem_wdata;
    wire [3:0]  mem_wstrb;
    reg  [31:0] mem_rdata = 32'd0;

    picorv32 #(
        .ENABLE_COUNTERS(0),
        .ENABLE_COUNTERS64(0),
        .ENABLE_REGS_16_31(1),
        .ENABLE_REGS_DUALPORT(1),
        .TWO_STAGE_SHIFT(1),
        .BARREL_SHIFTER(0),
        .TWO_CYCLE_COMPARE(0),
        .TWO_CYCLE_ALU(0),
        .COMPRESSED_ISA(0),
        .CATCH_MISALIGN(1),
        .CATCH_ILLINSN(1),
        .ENABLE_PCPI(0),
        .ENABLE_MUL(0),
        .ENABLE_FAST_MUL(0),
        .ENABLE_DIV(0),
        .ENABLE_IRQ(0),
        .PROGADDR_RESET(32'h0000_0000),
        .STACKADDR(32'h0000_4000)
    ) supervisor_cpu (
        .clk       (clk),
        .resetn    (resetn),
        .mem_valid (mem_valid),
        .mem_instr (mem_instr),
        .mem_ready (mem_ready),
        .mem_addr  (mem_addr),
        .mem_wdata (mem_wdata),
        .mem_wstrb (mem_wstrb),
        .mem_rdata (mem_rdata)
    );

    // -------------------------------------------------------------------------
    // 16 KB Firmware BRAM for PicoRV32 (0x0000_0000 - 0x0000_3FFF)
    // -------------------------------------------------------------------------
    localparam FW_WORDS = 4096;
    reg [31:0] fw_ram [0:FW_WORDS-1];

    initial begin
        $readmemh(`FW_HEX, fw_ram);
    end

    wire is_fw_ram  = (mem_addr[31:14] == 18'd0);
    wire is_io      = (mem_addr[31:12] == 20'h10000);
    wire is_tgt_ram = (mem_addr[31:14] == 18'h08000); // 0x2000_0000 - 0x2000_3FFF

    wire [11:0] fw_word_addr = mem_addr[13:2];
    reg  [31:0] fw_rdata     = 32'd0;
    wire        fw_sel       = mem_valid && !mem_ready && is_fw_ram;

    always @(posedge clk) begin
        if (fw_sel) begin
            if (mem_wstrb[0]) fw_ram[fw_word_addr][7:0]   <= mem_wdata[7:0];
            if (mem_wstrb[1]) fw_ram[fw_word_addr][15:8]  <= mem_wdata[15:8];
            if (mem_wstrb[2]) fw_ram[fw_word_addr][23:16] <= mem_wdata[23:16];
            if (mem_wstrb[3]) fw_ram[fw_word_addr][31:24] <= mem_wdata[31:24];
        end
        fw_rdata <= fw_ram[fw_word_addr];
    end

    // -------------------------------------------------------------------------
    // 16 KB Dual-Port BRAM for Target my_rv32i (4096 x 32-bit words)
    //   Port A (R/W): my_rv32i (or PicoRV32 when writing via pic_tgt_we)
    //   Port B (R/O): PicoRV32 live memory inspection
    // -------------------------------------------------------------------------
    reg [31:0] ram_tgt [0:4095];

    wire [31:0] tgt_mem_addr;
    wire [31:0] tgt_mem_wdata;
    wire [3:0]  tgt_mem_wstrb;
    reg  [31:0] tgt_mem_rdata = 32'd0;
    reg  [31:0] pic_tgt_rdata = 32'd0;
    wire        pic_tgt_we    = mem_valid && !mem_ready && is_tgt_ram && (mem_wstrb != 4'b0000);

    wire [11:0] port_a_addr  = pic_tgt_we ? mem_addr[13:2]  : tgt_mem_addr[13:2];
    wire [31:0] port_a_wdata = pic_tgt_we ? mem_wdata       : tgt_mem_wdata;
    wire [3:0]  port_a_wstrb = pic_tgt_we ? mem_wstrb       : tgt_mem_wstrb;

    // Port A: R/W
    always @(posedge clk) begin
        if (port_a_wstrb[0]) ram_tgt[port_a_addr][7:0]   <= port_a_wdata[7:0];
        if (port_a_wstrb[1]) ram_tgt[port_a_addr][15:8]  <= port_a_wdata[15:8];
        if (port_a_wstrb[2]) ram_tgt[port_a_addr][23:16] <= port_a_wdata[23:16];
        if (port_a_wstrb[3]) ram_tgt[port_a_addr][31:24] <= port_a_wdata[31:24];
        tgt_mem_rdata <= ram_tgt[port_a_addr];
    end

    // Port B: R/O for PicoRV32
    always @(posedge clk) begin
        pic_tgt_rdata <= ram_tgt[mem_addr[13:2]];
    end

    // -------------------------------------------------------------------------
    // Target RV32I Instance & Hardware Debug Controller
    // -------------------------------------------------------------------------
    reg        ctrl_run        = 1'b0;
    reg        ctrl_reset      = 1'b1;
    reg        ctrl_step_cycle = 1'b0;
    reg        ctrl_step_inst  = 1'b0;
    reg [15:0] bp_addr         = 16'h0000;
    reg        bp_en           = 1'b0;
    reg        bp_hit          = 1'b0;
    reg [23:0] div_reload      = 24'd0;
    reg [23:0] div_cnt         = 24'd0;
    reg [23:0] tgt_cycles      = 24'd0;
    reg [4:0]  dbg_reg_idx     = 5'd0;

    wire [31:0] dbg_pc, dbg_ir, dbg_reg_data;
    wire [3:0]  dbg_caps, dbg_state;
    wire        dbg_halted, inst_done;

    wire div_tick = (div_cnt == 24'd0);
    always @(posedge clk) begin
        if (!resetn || ctrl_reset || !ctrl_run)
            div_cnt <= 24'd0;
        else if (div_tick)
            div_cnt <= div_reload;
        else
            div_cnt <= div_cnt - 24'd1;
    end

    wire bp_match = bp_en && inst_done && (dbg_pc[15:0] == bp_addr);

    wire tgt_ce = !ctrl_reset && (
        ctrl_step_cycle ||
        ctrl_step_inst  ||
        (ctrl_run && div_tick && !bp_hit)
    );

    rv32i target_cpu (
        .clk          (clk),
        .rst          (!resetn || ctrl_reset),
        .ce           (tgt_ce),
        .mem_addr     (tgt_mem_addr),
        .mem_wdata    (tgt_mem_wdata),
        .mem_wstrb    (tgt_mem_wstrb),
        .mem_rdata    (tgt_mem_rdata),
        .dbg_caps     (dbg_caps),
        .dbg_pc       (dbg_pc),
        .dbg_ir       (dbg_ir),
        .dbg_state    (dbg_state),
        .dbg_halted   (dbg_halted),
        .inst_done    (inst_done),
        .dbg_reg_idx  (dbg_reg_idx),
        .dbg_reg_data (dbg_reg_data)
    );

    // -------------------------------------------------------------------------
    // UART (115200 baud @ 10 MHz)
    // -------------------------------------------------------------------------
    localparam BAUD_DIV = 87;

    reg [6:0] tx_div  = 7'd0;
    reg [3:0] tx_bit  = 4'd0;
    reg [9:0] tx_shf  = 10'h3FF;
    reg       tx_busy = 1'b0;

    assign uart_tx = tx_shf[0];

    always @(posedge clk) begin
        if (!resetn) begin
            tx_busy <= 1'b0;
            tx_shf  <= 10'h3FF;
            tx_div  <= 7'd0;
            tx_bit  <= 4'd0;
        end else if (tx_busy) begin
            if (tx_div == BAUD_DIV - 1) begin
                tx_div <= 7'd0;
                tx_shf <= {1'b1, tx_shf[9:1]};
                if (tx_bit == 4'd9)
                    tx_busy <= 1'b0;
                else
                    tx_bit <= tx_bit + 4'd1;
            end else begin
                tx_div <= tx_div + 7'd1;
            end
        end else if (mem_valid && !mem_ready && is_io && (mem_addr[11:0] == 12'h008) && mem_wstrb[0]) begin
            tx_shf  <= {1'b1, mem_wdata[7:0], 1'b0};
            tx_busy <= 1'b1;
            tx_div  <= 7'd0;
            tx_bit  <= 4'd0;
        end
    end

    reg [2:0] rx_sync   = 3'b111;
    reg [7:0] rx_div    = 8'd0;
    reg [3:0] rx_bit    = 4'd0;
    reg [7:0] rx_shf    = 8'd0;
    reg       rx_active = 1'b0;
    reg [7:0] rx_data   = 8'd0;
    reg       rx_ready  = 1'b0;

    always @(posedge clk) begin
        if (!resetn) begin
            rx_sync   <= 3'b111;
            rx_active <= 1'b0;
            rx_ready  <= 1'b0;
        end else begin
            rx_sync <= {rx_sync[1:0], uart_rx};

            if (mem_valid && !mem_ready && is_io && (mem_addr[11:0] == 12'h008) && (mem_wstrb == 4'b0000))
                rx_ready <= 1'b0;

            if (!rx_active) begin
                if (rx_sync[2] == 1'b1 && rx_sync[1] == 1'b0) begin
                    rx_active <= 1'b1;
                    rx_div    <= (BAUD_DIV / 2) + BAUD_DIV - 1;
                    rx_bit    <= 4'd0;
                end
            end else begin
                if (rx_div == 8'd0) begin
                    rx_div <= BAUD_DIV - 1;
                    if (rx_bit == 4'd8) begin
                        rx_active <= 1'b0;
                        if (rx_sync[1] == 1'b1) begin
                            rx_data  <= rx_shf;
                            rx_ready <= 1'b1;
                        end
                    end else begin
                        rx_shf <= {rx_sync[1], rx_shf[7:1]};
                        rx_bit <= rx_bit + 4'd1;
                    end
                end else begin
                    rx_div <= rx_div - 8'd1;
                end
            end
        end
    end

    // -------------------------------------------------------------------------
    // Cycle Counter, LED, Button & PicoRV32 MMIO Bus
    // -------------------------------------------------------------------------
    reg [31:0] cycle_cnt = 32'd0;
    reg        led_reg   = 1'b0;
    reg [1:0]  btn_sync  = 2'b11;
    reg        ram_wait  = 1'b0;

    assign led = ~led_reg;

    always @(posedge clk) begin
        if (!resetn) begin
            cycle_cnt       <= 32'd0;
            tgt_cycles      <= 24'd0;
            btn_sync        <= 2'b11;
            led_reg         <= 1'b0;
            ram_wait        <= 1'b0;
            ctrl_run        <= 1'b0;
            ctrl_reset      <= 1'b1;
            ctrl_step_cycle <= 1'b0;
            ctrl_step_inst  <= 1'b0;
            bp_addr         <= 16'h0000;
            bp_en           <= 1'b0;
            bp_hit          <= 1'b0;
            div_reload      <= 24'd0;
            dbg_reg_idx     <= 5'd0;
            mem_ready       <= 1'b0;
            mem_rdata       <= 32'd0;
        end else begin
            cycle_cnt       <= cycle_cnt + 32'd1;
            btn_sync        <= {btn_sync[0], btn};
            ctrl_step_cycle <= 1'b0;

            if (tgt_ce && !dbg_halted)
                tgt_cycles <= tgt_cycles + 24'd1;

            if (ctrl_reset)
                tgt_cycles <= 24'd0;

            if (ctrl_step_inst && (inst_done || dbg_halted))
                ctrl_step_inst <= 1'b0;

            if (bp_match) begin
                ctrl_run <= 1'b0;
                bp_hit   <= 1'b1;
            end

            mem_ready <= 1'b0;

            if (mem_valid && !mem_ready) begin
                if (is_fw_ram) begin
                    if (!ram_wait) begin
                        ram_wait <= 1'b1;
                    end else begin
                        ram_wait  <= 1'b0;
                        mem_ready <= 1'b1;
                        mem_rdata <= fw_rdata;
                    end
                end else if (is_tgt_ram) begin
                    if (!ram_wait) begin
                        ram_wait <= 1'b1;
                    end else begin
                        ram_wait  <= 1'b0;
                        mem_ready <= 1'b1;
                        mem_rdata <= pic_tgt_rdata;
                    end
                end else if (is_io) begin
                    mem_ready <= 1'b1;
                    case (mem_addr[11:0])
                        12'h000: begin
                            if (mem_wstrb[0]) led_reg <= mem_wdata[0];
                            mem_rdata <= {31'd0, led_reg};
                        end
                        12'h004: mem_rdata <= {31'd0, ~btn_sync[1]};
                        12'h008: mem_rdata <= {24'd0, rx_data};
                        12'h00C: mem_rdata <= {30'd0, rx_ready, tx_busy};
                        12'h010: mem_rdata <= cycle_cnt;

                        12'h100: begin
                            if (mem_wstrb[0]) begin
                                ctrl_run        <= mem_wdata[0];
                                ctrl_step_cycle <= mem_wdata[1];
                                ctrl_step_inst  <= mem_wdata[2];
                                ctrl_reset      <= mem_wdata[3];
                                if (mem_wdata[0] || mem_wdata[1] || mem_wdata[2] || mem_wdata[3])
                                    bp_hit <= 1'b0;
                            end
                            mem_rdata <= {27'd0, ctrl_reset, bp_hit, dbg_halted, ctrl_step_inst, ctrl_run};
                        end
                        12'h104: mem_rdata <= dbg_pc;
                        12'h108: mem_rdata <= dbg_ir;
                        12'h10C: mem_rdata <= {dbg_caps, tgt_cycles, dbg_state};
                        12'h110: begin
                            if (mem_wstrb[0]) dbg_reg_idx <= mem_wdata[4:0];
                            mem_rdata <= dbg_reg_data;
                        end
                        12'h114: begin
                            if (mem_wstrb != 4'b0000) begin
                                bp_addr <= mem_wdata[15:0];
                                bp_en   <= mem_wdata[16];
                                bp_hit  <= 1'b0;
                            end
                            mem_rdata <= {15'd0, bp_en, bp_addr};
                        end
                        12'h120: begin
                            if (mem_wstrb != 4'b0000)
                                div_reload <= mem_wdata[23:0];
                            mem_rdata <= {8'd0, div_reload};
                        end
                        default: mem_rdata <= 32'd0;
                    endcase
                end else begin
                    mem_ready <= 1'b1;
                    mem_rdata <= 32'd0;
                end
            end
        end
    end

endmodule
