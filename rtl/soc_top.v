// =============================================================================
// Module      : soc_top
// Project     : SoC Physical Design Final Project (Cadence GPDK 45nm)
// Description : Top level SoC for the RTL-to-GDSII flow.
//
//   * Master      : rv32i_core (5-stage RV32I, single master, I/D ports)
//   * Interconnect: soc_bus (address decode, I-fetch lower priority)
//   * Memory      : sram_2k_macro (1024 x 32, hard macro) + sram_ctrl
//   * Accelerator : 4x4 systolic MAC array + accel_wrapper (MMIO)
//   * Peripherals : timer, UART (8N1), GPIO - all MMIO
//
// Clock domain  : single `i_clk` (100 MHz target, 200 MHz stretch)
// Reset         : asynchronous, active-low
// =============================================================================
`default_nettype none

module soc_top (
    input  wire        i_clk,
    input  wire        i_resetn,

    // UART
    input  wire        i_uart_rxd,
    output wire        o_uart_txd,

    // GPIO
    input  wire [15:0] i_gpio_in,
    output wire [15:0] o_gpio_out,
    output wire [15:0] o_gpio_oe
);

    // CPU <-> bus
    wire        w_cpu_imem_req;
    wire [31:0] w_cpu_imem_addr;
    wire [31:0] w_cpu_imem_rdata;
    wire        w_cpu_imem_ready;

    wire        w_cpu_dmem_req;
    wire        w_cpu_dmem_we;
    wire [3:0]  w_cpu_dmem_be;
    wire [31:0] w_cpu_dmem_addr;
    wire [31:0] w_cpu_dmem_wdata;
    wire [31:0] w_cpu_dmem_rdata;
    wire        w_cpu_dmem_ready;

    // bus <-> slaves
    wire        w_sram_req;
    wire        w_sram_we;
    wire [3:0]  w_sram_be;
    wire [11:0] w_sram_addr;
    wire [31:0] w_sram_wdata;
    wire [31:0] w_sram_rdata;
    wire        w_sram_ready;

    wire        w_accel_req;
    wire        w_accel_we;
    wire [7:0]  w_accel_addr;
    wire [31:0] w_accel_wdata;
    wire [31:0] w_accel_rdata;
    wire        w_accel_ready;

    wire        w_timer_req;
    wire        w_timer_we;
    wire [4:0]  w_timer_addr;
    wire [31:0] w_timer_wdata;
    wire [31:0] w_timer_rdata;
    wire        w_timer_ready;

    wire        w_uart_req;
    wire        w_uart_we;
    wire [4:0]  w_uart_addr;
    wire [31:0] w_uart_wdata;
    wire [31:0] w_uart_rdata;
    wire        w_uart_ready;

    wire        w_gpio_req;
    wire        w_gpio_we;
    wire [4:0]  w_gpio_addr;
    wire [31:0] w_gpio_wdata;
    wire [31:0] w_gpio_rdata;
    wire        w_gpio_ready;

    // -------------------------------------------------------------------------
    // Master CPU
    // -------------------------------------------------------------------------
    rv32i_core u_cpu (
        .i_clk        (i_clk),
        .i_resetn     (i_resetn),
        .o_imem_req   (w_cpu_imem_req),
        .o_imem_addr  (w_cpu_imem_addr),
        .i_imem_rdata (w_cpu_imem_rdata),
        .i_imem_ready (w_cpu_imem_ready),
        .o_dmem_req   (w_cpu_dmem_req),
        .o_dmem_we    (w_cpu_dmem_we),
        .o_dmem_be    (w_cpu_dmem_be),
        .o_dmem_addr  (w_cpu_dmem_addr),
        .o_dmem_wdata (w_cpu_dmem_wdata),
        .i_dmem_rdata (w_cpu_dmem_rdata),
        .i_dmem_ready (w_cpu_dmem_ready)
    );

    // -------------------------------------------------------------------------
    // System bus
    // -------------------------------------------------------------------------
    soc_bus u_bus (
        .i_clk         (i_clk),
        .i_resetn      (i_resetn),
        .i_imem_req    (w_cpu_imem_req),
        .i_imem_addr   (w_cpu_imem_addr),
        .o_imem_rdata  (w_cpu_imem_rdata),
        .o_imem_ready  (w_cpu_imem_ready),
        .i_dmem_req    (w_cpu_dmem_req),
        .i_dmem_we     (w_cpu_dmem_we),
        .i_dmem_be     (w_cpu_dmem_be),
        .i_dmem_addr   (w_cpu_dmem_addr),
        .i_dmem_wdata  (w_cpu_dmem_wdata),
        .o_dmem_rdata  (w_cpu_dmem_rdata),
        .o_dmem_ready  (w_cpu_dmem_ready),
        .o_sram_req    (w_sram_req),
        .o_sram_we     (w_sram_we),
        .o_sram_be     (w_sram_be),
        .o_sram_addr   (w_sram_addr),
        .o_sram_wdata  (w_sram_wdata),
        .i_sram_rdata  (w_sram_rdata),
        .i_sram_ready  (w_sram_ready),
        .o_accel_req   (w_accel_req),
        .o_accel_we    (w_accel_we),
        .o_accel_addr  (w_accel_addr),
        .o_accel_wdata (w_accel_wdata),
        .i_accel_rdata (w_accel_rdata),
        .i_accel_ready (w_accel_ready),
        .o_timer_req   (w_timer_req),
        .o_timer_we    (w_timer_we),
        .o_timer_addr  (w_timer_addr),
        .o_timer_wdata (w_timer_wdata),
        .i_timer_rdata (w_timer_rdata),
        .i_timer_ready (w_timer_ready),
        .o_uart_req    (w_uart_req),
        .o_uart_we     (w_uart_we),
        .o_uart_addr   (w_uart_addr),
        .o_uart_wdata  (w_uart_wdata),
        .i_uart_rdata  (w_uart_rdata),
        .i_uart_ready  (w_uart_ready),
        .o_gpio_req    (w_gpio_req),
        .o_gpio_we     (w_gpio_we),
        .o_gpio_addr   (w_gpio_addr),
        .o_gpio_wdata  (w_gpio_wdata),
        .i_gpio_rdata  (w_gpio_rdata),
        .i_gpio_ready  (w_gpio_ready)
    );

    // -------------------------------------------------------------------------
    // Memory subsystem: 4 KB SRAM hard macro
    // -------------------------------------------------------------------------
    sram_ctrl u_sram_ctrl (
        .i_clk    (i_clk),
        .i_resetn (i_resetn),
        .i_req    (w_sram_req),
        .i_we     (w_sram_we),
        .i_be     (w_sram_be),
        .i_addr   (w_sram_addr),
        .i_wdata  (w_sram_wdata),
        .o_rdata  (w_sram_rdata),
        .o_ready  (w_sram_ready)
    );

    // -------------------------------------------------------------------------
    // Hardware accelerator
    // -------------------------------------------------------------------------
    accel_wrapper u_accel (
        .i_clk    (i_clk),
        .i_resetn (i_resetn),
        .i_req    (w_accel_req),
        .i_we     (w_accel_we),
        .i_addr   (w_accel_addr),
        .i_wdata  (w_accel_wdata),
        .o_rdata  (w_accel_rdata),
        .o_ready  (w_accel_ready)
    );

    // -------------------------------------------------------------------------
    // Peripherals
    // -------------------------------------------------------------------------
    soc_timer u_timer (
        .i_clk    (i_clk),
        .i_resetn (i_resetn),
        .i_req    (w_timer_req),
        .i_we     (w_timer_we),
        .i_addr   (w_timer_addr),
        .i_wdata  (w_timer_wdata),
        .o_rdata  (w_timer_rdata),
        .o_ready  (w_timer_ready)
    );

    soc_uart #(
        .PR_CLKS_PER_BIT (868)
    ) u_uart (
        .i_clk      (i_clk),
        .i_resetn   (i_resetn),
        .i_req      (w_uart_req),
        .i_we       (w_uart_we),
        .i_addr     (w_uart_addr),
        .i_wdata    (w_uart_wdata),
        .o_rdata    (w_uart_rdata),
        .o_ready    (w_uart_ready),
        .i_uart_rxd (i_uart_rxd),
        .o_uart_txd (o_uart_txd)
    );

    soc_gpio u_gpio (
        .i_clk      (i_clk),
        .i_resetn   (i_resetn),
        .i_req      (w_gpio_req),
        .i_we       (w_gpio_we),
        .i_addr     (w_gpio_addr),
        .i_wdata    (w_gpio_wdata),
        .o_rdata    (w_gpio_rdata),
        .o_ready    (w_gpio_ready),
        .i_gpio_in  (i_gpio_in),
        .o_gpio_out (o_gpio_out),
        .o_gpio_oe  (o_gpio_oe)
    );

endmodule

`default_nettype wire
