// =============================================================================
// Module      : soc_bus
// Project     : SoC Physical Design Final Project (Cadence GPDK 45nm)
// Description : Single-cycle-issue system bus with address decode.
//               Two masters (instruction fetch has lower priority than the
//               load/store unit) and five slaves.
//
//               Memory map (byte addresses)
//                 0x0000_0000 - 0x0000_0FFF : SRAM 4 KB (sram_2k_macro)
//                 0x1000_0000 - 0x1000_00FF : Accelerator MMIO
//                 0x2000_0000 - 0x2000_001F : Timer
//                 0x2000_0100 - 0x2000_011F : UART
//                 0x2000_0200 - 0x2000_021F : GPIO
// =============================================================================
`default_nettype none

module soc_bus (
    input  wire        i_clk,
    input  wire        i_resetn,

    // Master 0: instruction fetch
    input  wire        i_imem_req,
    input  wire [31:0] i_imem_addr,
    output reg  [31:0] o_imem_rdata,
    output reg         o_imem_ready,

    // Master 1: load/store
    input  wire        i_dmem_req,
    input  wire        i_dmem_we,
    input  wire [3:0]  i_dmem_be,
    input  wire [31:0] i_dmem_addr,
    input  wire [31:0] i_dmem_wdata,
    output reg  [31:0] o_dmem_rdata,
    output reg         o_dmem_ready,

    // Slave 0: SRAM
    output wire        o_sram_req,
    output wire        o_sram_we,
    output wire [3:0]  o_sram_be,
    output wire [11:0] o_sram_addr,
    output wire [31:0] o_sram_wdata,
    input  wire [31:0] i_sram_rdata,
    input  wire        i_sram_ready,

    // Slave 1: accelerator
    output wire        o_accel_req,
    output wire        o_accel_we,
    output wire [7:0]  o_accel_addr,
    output wire [31:0] o_accel_wdata,
    input  wire [31:0] i_accel_rdata,
    input  wire        i_accel_ready,

    // Slave 2: timer
    output wire        o_timer_req,
    output wire        o_timer_we,
    output wire [4:0]  o_timer_addr,
    output wire [31:0] o_timer_wdata,
    input  wire [31:0] i_timer_rdata,
    input  wire        i_timer_ready,

    // Slave 3: UART
    output wire        o_uart_req,
    output wire        o_uart_we,
    output wire [4:0]  o_uart_addr,
    output wire [31:0] o_uart_wdata,
    input  wire [31:0] i_uart_rdata,
    input  wire        i_uart_ready,

    // Slave 4: GPIO
    output wire        o_gpio_req,
    output wire        o_gpio_we,
    output wire [4:0]  o_gpio_addr,
    output wire [31:0] o_gpio_wdata,
    input  wire [31:0] i_gpio_rdata,
    input  wire        i_gpio_ready
);

    localparam [1:0] LP_IDLE = 2'd0;
    localparam [1:0] LP_WAIT = 2'd1;
    localparam [1:0] LP_RESP = 2'd2;

    reg [1:0]  reg_state;
    reg        reg_master;      // 0 = imem, 1 = dmem
    reg [31:0] reg_addr;
    reg        reg_we;
    reg [3:0]  reg_be;
    reg [31:0] reg_wdata;
    reg [31:0] reg_rdata;

    // -------------------------------------------------------------------------
    // Address decode (registered address)
    // -------------------------------------------------------------------------
    wire w_sel_sram   = (reg_addr[31:12] == 20'h00000);
    wire w_sel_accel  = (reg_addr[31:24] == 8'h10);
    wire w_sel_periph = (reg_addr[31:12] == 20'h20000);
    wire w_sel_timer  = w_sel_periph && (reg_addr[11:8] == 4'h0);
    wire w_sel_uart   = w_sel_periph && (reg_addr[11:8] == 4'h1);
    wire w_sel_gpio   = w_sel_periph && (reg_addr[11:8] == 4'h2);
    wire w_sel_none   = !(w_sel_sram || w_sel_accel || w_sel_timer ||
                          w_sel_uart || w_sel_gpio);

    wire w_slave_ready = (w_sel_sram  && i_sram_ready)  ||
                         (w_sel_accel && i_accel_ready) ||
                         (w_sel_timer && i_timer_ready) ||
                         (w_sel_uart  && i_uart_ready)  ||
                         (w_sel_gpio  && i_gpio_ready)  ||
                         w_sel_none;

    wire [31:0] w_slave_rdata = w_sel_sram  ? i_sram_rdata  :
                                w_sel_accel ? i_accel_rdata :
                                w_sel_timer ? i_timer_rdata :
                                w_sel_uart  ? i_uart_rdata  :
                                w_sel_gpio  ? i_gpio_rdata  : 32'd0;

    // -------------------------------------------------------------------------
    // Slave request generation (only while waiting for a response)
    // -------------------------------------------------------------------------
    assign o_sram_req   = (reg_state == LP_WAIT) && w_sel_sram;
    assign o_sram_we    = reg_we;
    assign o_sram_be    = reg_be;
    assign o_sram_addr  = reg_addr[11:0];
    assign o_sram_wdata = reg_wdata;

    assign o_accel_req   = (reg_state == LP_WAIT) && w_sel_accel;
    assign o_accel_we    = reg_we;
    assign o_accel_addr  = reg_addr[7:0];
    assign o_accel_wdata = reg_wdata;

    assign o_timer_req   = (reg_state == LP_WAIT) && w_sel_timer;
    assign o_timer_we    = reg_we;
    assign o_timer_addr  = reg_addr[4:0];
    assign o_timer_wdata = reg_wdata;

    assign o_uart_req   = (reg_state == LP_WAIT) && w_sel_uart;
    assign o_uart_we    = reg_we;
    assign o_uart_addr  = reg_addr[4:0];
    assign o_uart_wdata = reg_wdata;

    assign o_gpio_req   = (reg_state == LP_WAIT) && w_sel_gpio;
    assign o_gpio_we    = reg_we;
    assign o_gpio_addr  = reg_addr[4:0];
    assign o_gpio_wdata = reg_wdata;

    // -------------------------------------------------------------------------
    // Master response
    // -------------------------------------------------------------------------
    always @(*) begin : p_master_rsp
        o_imem_ready = 1'b0;
        o_imem_rdata = 32'd0;
        o_dmem_ready = 1'b0;
        o_dmem_rdata = 32'd0;
        if (reg_state == LP_RESP) begin
            if (reg_master == 1'b0) begin
                o_imem_ready = 1'b1;
                o_imem_rdata = reg_rdata;
            end else begin
                o_dmem_ready = 1'b1;
                o_dmem_rdata = reg_rdata;
            end
        end
    end

    // -------------------------------------------------------------------------
    // Bus FSM
    // -------------------------------------------------------------------------
    always @(posedge i_clk or negedge i_resetn) begin : p_bus
        if (!i_resetn) begin
            reg_state  <= LP_IDLE;
            reg_master <= 1'b0;
            reg_addr   <= 32'd0;
            reg_we     <= 1'b0;
            reg_be     <= 4'd0;
            reg_wdata  <= 32'd0;
            reg_rdata  <= 32'd0;
        end else begin
            case (reg_state)
                LP_IDLE: begin
                    if (i_dmem_req) begin
                        reg_master <= 1'b1;
                        reg_addr   <= i_dmem_addr;
                        reg_we     <= i_dmem_we;
                        reg_be     <= i_dmem_be;
                        reg_wdata  <= i_dmem_wdata;
                        reg_state  <= LP_WAIT;
                    end else if (i_imem_req) begin
                        reg_master <= 1'b0;
                        reg_addr   <= i_imem_addr;
                        reg_we     <= 1'b0;
                        reg_be     <= 4'b1111;
                        reg_wdata  <= 32'd0;
                        reg_state  <= LP_WAIT;
                    end
                end

                LP_WAIT: begin
                    if (w_slave_ready) begin
                        reg_rdata <= w_slave_rdata;
                        reg_state <= LP_RESP;
                    end
                end

                LP_RESP: begin
                    reg_state <= LP_IDLE;
                end

                default: reg_state <= LP_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
