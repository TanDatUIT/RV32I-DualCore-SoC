// =============================================================================
// Interface   : soc_pin_if
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Top-level pin interface for soc_top with synchronous clocking
//               block, UART 8-N-1 bit-bang helpers, SPI loopback/driver mux,
//               reset control, and backdoor I-SRAM reload handshake.
// =============================================================================
`timescale 1ns / 1ps

interface soc_pin_if (
    input logic clk
);
    // Active-low async reset
    logic        resetn;

    // UART pins
    logic        i_uart_rxd;
    logic        o_uart_txd;

    // GPIO pins
    logic [15:0] i_gpio_in;
    logic [15:0] o_gpio_out;
    logic [15:0] o_gpio_oe;

    // SPI Master pins + loopback/responder mux
    logic        o_spi_sclk;
    logic        o_spi_mosi;
    logic        o_spi_cs_n;
    logic        spi_loopback_en;
    logic        spi_miso_drv;
    wire         i_spi_miso;

    // Watchdog reset observation pulse
    logic        o_wdt_rst;

    // Zero-delay combinational loopback when spi_loopback_en == 1
    assign i_spi_miso = spi_loopback_en ? o_spi_mosi : spi_miso_drv;

    // Backdoor firmware preload handshake (handled by tb_soc_uvm_top)
    string       reload_hex_path;
    bit          clear_sram_on_load;
    bit          reload_done_flag;
    event        ev_reload_isram;

    initial begin
        resetn             = 1'b0;
        i_uart_rxd         = 1'b1;
        i_gpio_in          = 16'h0000;
        spi_loopback_en    = 1'b1;
        spi_miso_drv       = 1'b0;
        clear_sram_on_load = 1'b1;
        reload_done_flag   = 1'b0;
    end

    // Synchronous clocking block for monitors
    clocking mon_cb @(posedge clk);
        default input #1step;
        input resetn;
        input i_uart_rxd;
        input o_uart_txd;
        input i_gpio_in;
        input o_gpio_out;
        input o_gpio_oe;
        input o_spi_sclk;
        input o_spi_mosi;
        input i_spi_miso;
        input o_spi_cs_n;
        input o_wdt_rst;
    endclocking

    // Wait N rising clock edges
    task automatic wait_cycles(input int unsigned n);
        repeat (n) @(posedge clk);
    endtask

    // Apply clean active-low reset pulse
    task automatic apply_reset(input int unsigned hold_cycles = 10);
        resetn     = 1'b0;
        i_uart_rxd = 1'b1;
        repeat (hold_cycles) @(posedge clk);
        @(negedge clk);
        resetn     = 1'b1;
        @(posedge clk);
    endtask

    // Request tb_soc_uvm_top to preload I-SRAM (race-free level-sensitive wait)
    task automatic request_isram_load(
        input string hex_path,
        input bit    clear_sram = 1'b1
    );
        reload_hex_path    = hex_path;
        clear_sram_on_load = clear_sram;
        reload_done_flag   = 1'b0;
        -> ev_reload_isram;
        wait (reload_done_flag === 1'b1);
    endtask

    // Drive a single 8-N-1 UART byte (LSB first) onto i_uart_rxd
    task automatic uart_send_byte(
        input logic [7:0]  data,
        input int unsigned clks_per_bit   = 16,
        input int unsigned post_stop_clks = 2
    );
        int unsigned b;
        // Start bit
        @(posedge clk);
        i_uart_rxd <= 1'b0;
        repeat (clks_per_bit) @(posedge clk);

        // 8 data bits, LSB first
        for (b = 0; b < 8; b++) begin
            i_uart_rxd <= data[b];
            repeat (clks_per_bit) @(posedge clk);
        end

        // Stop bit + inter-frame guard
        i_uart_rxd <= 1'b1;
        repeat (clks_per_bit + post_stop_clks) @(posedge clk);
    endtask

    // Receive a single 8-N-1 UART byte from o_uart_txd with cycle timeout
    task automatic uart_recv_byte(
        output logic [7:0]  data,
        output bit          timed_out,
        input  int unsigned clks_per_bit = 16,
        input  int unsigned timeout_clks = 100000
    );
        int unsigned waited;
        int unsigned b;
        data      = 8'h00;
        timed_out = 1'b0;
        waited    = 0;

        // Wait for start bit (o_uart_txd == 0) while out of reset
        while (1) begin
            @(posedge clk);
            if (resetn === 1'b1 && o_uart_txd === 1'b0) begin
                break;
            end
            waited++;
            if (waited >= timeout_clks) begin
                timed_out = 1'b1;
                return;
            end
        end

        // Move to center of start bit
        repeat (clks_per_bit / 2) @(posedge clk);

        // Sample 8 data bits at bit centers
        for (b = 0; b < 8; b++) begin
            repeat (clks_per_bit) @(posedge clk);
            data[b] = o_uart_txd;
        end

        // Advance past last data bit into stop/idle
        repeat ((clks_per_bit / 2) + 2) @(posedge clk);
    endtask

endinterface
