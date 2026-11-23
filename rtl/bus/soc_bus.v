// =============================================================================
// Module      : soc_bus
// Project     : SoC Physical Design Final Project (Cadence GPDK 45nm)
// Description : Dual-channel Harvard interconnect with multi-master arbiter
//               (CPU I-Fetch, CPU Data Load/Store, DMA Master) and boot-region
//               write protection.
//
//               Channel 1 (I-SRAM fast path): CPU I-fetch runs in parallel with
//               D-SRAM / MMIO accesses whenever D-Bus is not targeting I-SRAM.
//               Channel 2 (Data/MMIO arbiter): CPU D-Bus has higher priority
//               than DMA Master.
//
//               Memory map (byte addresses)
//                 0x0000_0000 - 0x0000_0FFF : I-SRAM 4 KB (Boot region 0x000-0x1FF)
//                 0x0000_1000 - 0x0000_1FFF : D-SRAM 4 KB
//                 0x1000_0000 - 0x1000_00FF : Mini-NPU Accelerator MMIO
//                 0x1000_0100 - 0x1000_01FF : DMA Controller MMIO
//                 0x2000_0000 - 0x2000_00FF : Timer
//                 0x2000_0100 - 0x2000_01FF : UART
//                 0x2000_0200 - 0x2000_02FF : GPIO
//                 0x2000_0300 - 0x2000_03FF : HW CRC32
//                 0x2000_0400 - 0x2000_04FF : SPI Master
//                 0x2000_0500 - 0x2000_05FF : SysCtrl (Boot-Lock, WDT, Perf)
// =============================================================================
`default_nettype none

module soc_bus (
    input  wire        i_clk,
    input  wire        i_resetn,

    // Master 0: CPU instruction fetch
    input  wire        i_imem_req,
    input  wire [31:0] i_imem_addr,
    output wire [31:0] o_imem_rdata,
    output wire        o_imem_ready,

    // Master 1: CPU load/store (highest priority on Data/MMIO)
    input  wire        i_dmem_req,
    input  wire        i_dmem_we,
    input  wire [3:0]  i_dmem_be,
    input  wire [31:0] i_dmem_addr,
    input  wire [31:0] i_dmem_wdata,
    output reg  [31:0] o_dmem_rdata,
    output reg         o_dmem_ready,

    // Master 2: DMA engine
    input  wire        i_dma_req,
    input  wire        i_dma_we,
    input  wire [3:0]  i_dma_be,
    input  wire [31:0] i_dma_addr,
    input  wire [31:0] i_dma_wdata,
    output reg  [31:0] o_dma_rdata,
    output reg         o_dma_ready,

    // Security control
    input  wire        i_boot_lock,
    output reg         o_boot_lock_viol,

    // Slave 0: I-SRAM
    output reg         o_isram_req,
    output reg         o_isram_we,
    output reg  [3:0]  o_isram_be,
    output reg  [11:0] o_isram_addr,
    output reg  [31:0] o_isram_wdata,
    input  wire [31:0] i_isram_rdata,
    input  wire        i_isram_ready,

    // Slave 1: D-SRAM
    output wire        o_dsram_req,
    output wire        o_dsram_we,
    output wire [3:0]  o_dsram_be,
    output wire [11:0] o_dsram_addr,
    output wire [31:0] o_dsram_wdata,
    input  wire [31:0] i_dsram_rdata,
    input  wire        i_dsram_ready,

    // Slave 2: Mini-NPU Accelerator
    output wire        o_accel_req,
    output wire        o_accel_we,
    output wire [7:0]  o_accel_addr,
    output wire [31:0] o_accel_wdata,
    input  wire [31:0] i_accel_rdata,
    input  wire        i_accel_ready,

    // Slave 3: DMA Slave Registers
    output wire        o_dmacfg_req,
    output wire        o_dmacfg_we,
    output wire [7:0]  o_dmacfg_addr,
    output wire [31:0] o_dmacfg_wdata,
    input  wire [31:0] i_dmacfg_rdata,
    input  wire        i_dmacfg_ready,

    // Slave 4: Timer
    output wire        o_timer_req,
    output wire        o_timer_we,
    output wire [4:0]  o_timer_addr,
    output wire [31:0] o_timer_wdata,
    input  wire [31:0] i_timer_rdata,
    input  wire        i_timer_ready,

    // Slave 5: UART
    output wire        o_uart_req,
    output wire        o_uart_we,
    output wire [4:0]  o_uart_addr,
    output wire [31:0] o_uart_wdata,
    input  wire [31:0] i_uart_rdata,
    input  wire        i_uart_ready,

    // Slave 6: GPIO
    output wire        o_gpio_req,
    output wire        o_gpio_we,
    output wire [4:0]  o_gpio_addr,
    output wire [31:0] o_gpio_wdata,
    input  wire [31:0] i_gpio_rdata,
    input  wire        i_gpio_ready,

    // Slave 7: HW CRC32
    output wire        o_crc_req,
    output wire        o_crc_we,
    output wire [4:0]  o_crc_addr,
    output wire [31:0] o_crc_wdata,
    input  wire [31:0] i_crc_rdata,
    input  wire        i_crc_ready,

    // Slave 8: SPI Master
    output wire        o_spi_req,
    output wire        o_spi_we,
    output wire [4:0]  o_spi_addr,
    output wire [31:0] o_spi_wdata,
    input  wire [31:0] i_spi_rdata,
    input  wire        i_spi_ready,

    // Slave 9: SysCtrl
    output wire        o_sys_req,
    output wire        o_sys_we,
    output wire [5:0]  o_sys_addr,
    output wire [31:0] o_sys_wdata,
    input  wire [31:0] i_sys_rdata,
    input  wire        i_sys_ready
);

    localparam [1:0] LP_IS_IDLE = 2'd0;
    localparam [1:0] LP_IS_IMEM = 2'd1;
    localparam [1:0] LP_IS_DBUS = 2'd2;

    localparam [1:0] LP_D_IDLE  = 2'd0;
    localparam [1:0] LP_D_WAIT  = 2'd1;
    localparam [1:0] LP_D_RESP  = 2'd2;

    reg [1:0]  reg_isram_state;
    reg [1:0]  reg_d_state;
    reg        reg_d_master;    // 0 = CPU dmem, 1 = DMA
    reg [31:0] reg_d_addr;
    reg        reg_d_we;
    reg [3:0]  reg_d_be;
    reg [31:0] reg_d_wdata;
    reg [31:0] reg_d_rdata;

    // -------------------------------------------------------------------------
    // Data/MMIO address decode (registered address)
    // -------------------------------------------------------------------------
    wire w_sel_isram  = (reg_d_addr[31:12] == 20'h00000);
    wire w_sel_dsram  = (reg_d_addr[31:12] == 20'h00001);
    wire w_sel_accel  = (reg_d_addr[31:8]  == 24'h100000);
    wire w_sel_dmacfg = (reg_d_addr[31:8]  == 24'h100001);
    wire w_sel_timer  = (reg_d_addr[31:8]  == 24'h200000);
    wire w_sel_uart   = (reg_d_addr[31:8]  == 24'h200001);
    wire w_sel_gpio   = (reg_d_addr[31:8]  == 24'h200002);
    wire w_sel_crc    = (reg_d_addr[31:8]  == 24'h200003);
    wire w_sel_spi    = (reg_d_addr[31:8]  == 24'h200004);
    wire w_sel_sys    = (reg_d_addr[31:8]  == 24'h200005);
    wire w_sel_none   = !(w_sel_isram || w_sel_dsram || w_sel_accel ||
                          w_sel_dmacfg || w_sel_timer || w_sel_uart ||
                          w_sel_gpio || w_sel_crc || w_sel_spi || w_sel_sys);

    // Boot-region protection: 0x0000_0000 .. 0x0000_01FF (first 512 bytes)
    wire w_boot_prot_hit = i_boot_lock && reg_d_we && w_sel_isram &&
                           (reg_d_addr[11:9] == 3'b000);

    // Prevent DMA from writing/reading its own MMIO registers
    wire w_dma_self_hit  = w_sel_dmacfg && (reg_d_master == 1'b1);

    // -------------------------------------------------------------------------
    // Channel 1: I-SRAM arbitration (I-fetch vs D-Bus targeting I-SRAM)
    // -------------------------------------------------------------------------
    wire w_dbus_wants_isram = (reg_d_state == LP_D_WAIT) && w_sel_isram &&
                              !w_boot_prot_hit;
    wire w_isram_dbus_done  = (reg_isram_state == LP_IS_DBUS) && i_isram_ready;

    always @(*) begin : p_isram_mux
        o_isram_req   = 1'b0;
        o_isram_we    = 1'b0;
        o_isram_be    = 4'b1111;
        o_isram_addr  = 12'd0;
        o_isram_wdata = 32'd0;

        if (reg_isram_state == LP_IS_IDLE) begin
            if (w_dbus_wants_isram) begin
                o_isram_req   = 1'b1;
                o_isram_we    = reg_d_we;
                o_isram_be    = reg_d_be;
                o_isram_addr  = reg_d_addr[11:0];
                o_isram_wdata = reg_d_wdata;
            end else if (i_imem_req) begin
                o_isram_req   = 1'b1;
                o_isram_we    = 1'b0;
                o_isram_be    = 4'b1111;
                o_isram_addr  = i_imem_addr[11:0];
                o_isram_wdata = 32'd0;
            end
        end
    end

    assign o_imem_ready = (reg_isram_state == LP_IS_IMEM) && i_isram_ready;
    assign o_imem_rdata = o_imem_ready ? i_isram_rdata : 32'd0;

    always @(posedge i_clk or negedge i_resetn) begin : p_isram_arb
        if (!i_resetn) begin
            reg_isram_state <= LP_IS_IDLE;
        end else begin
            case (reg_isram_state)
                LP_IS_IDLE: begin
                    if (w_dbus_wants_isram) begin
                        reg_isram_state <= LP_IS_DBUS;
                    end else if (i_imem_req) begin
                        reg_isram_state <= LP_IS_IMEM;
                    end
                end
                LP_IS_IMEM: begin
                    if (i_isram_ready) begin
                        reg_isram_state <= LP_IS_IDLE;
                    end
                end
                LP_IS_DBUS: begin
                    if (i_isram_ready) begin
                        reg_isram_state <= LP_IS_IDLE;
                    end
                end
                default: reg_isram_state <= LP_IS_IDLE;
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // Channel 2: Data / MMIO slave request & response mux
    // -------------------------------------------------------------------------
    assign o_dsram_req   = (reg_d_state == LP_D_WAIT) && w_sel_dsram;
    assign o_dsram_we    = reg_d_we;
    assign o_dsram_be    = reg_d_be;
    assign o_dsram_addr  = reg_d_addr[11:0];
    assign o_dsram_wdata = reg_d_wdata;

    assign o_accel_req   = (reg_d_state == LP_D_WAIT) && w_sel_accel;
    assign o_accel_we    = reg_d_we;
    assign o_accel_addr  = reg_d_addr[7:0];
    assign o_accel_wdata = reg_d_wdata;

    assign o_dmacfg_req   = (reg_d_state == LP_D_WAIT) && w_sel_dmacfg && !w_dma_self_hit;
    assign o_dmacfg_we    = reg_d_we;
    assign o_dmacfg_addr  = reg_d_addr[7:0];
    assign o_dmacfg_wdata = reg_d_wdata;

    assign o_timer_req   = (reg_d_state == LP_D_WAIT) && w_sel_timer;
    assign o_timer_we    = reg_d_we;
    assign o_timer_addr  = reg_d_addr[4:0];
    assign o_timer_wdata = reg_d_wdata;

    assign o_uart_req    = (reg_d_state == LP_D_WAIT) && w_sel_uart;
    assign o_uart_we     = reg_d_we;
    assign o_uart_addr   = reg_d_addr[4:0];
    assign o_uart_wdata  = reg_d_wdata;

    assign o_gpio_req    = (reg_d_state == LP_D_WAIT) && w_sel_gpio;
    assign o_gpio_we     = reg_d_we;
    assign o_gpio_addr   = reg_d_addr[4:0];
    assign o_gpio_wdata  = reg_d_wdata;

    assign o_crc_req     = (reg_d_state == LP_D_WAIT) && w_sel_crc;
    assign o_crc_we      = reg_d_we;
    assign o_crc_addr    = reg_d_addr[4:0];
    assign o_crc_wdata   = reg_d_wdata;

    assign o_spi_req     = (reg_d_state == LP_D_WAIT) && w_sel_spi;
    assign o_spi_we      = reg_d_we;
    assign o_spi_addr    = reg_d_addr[4:0];
    assign o_spi_wdata   = reg_d_wdata;

    assign o_sys_req     = (reg_d_state == LP_D_WAIT) && w_sel_sys;
    assign o_sys_we      = reg_d_we;
    assign o_sys_addr    = reg_d_addr[5:0];
    assign o_sys_wdata   = reg_d_wdata;

    wire w_dslave_ready = (w_sel_isram && (w_boot_prot_hit || w_isram_dbus_done)) ||
                          (w_sel_dsram && i_dsram_ready)  ||
                          (w_sel_accel && i_accel_ready)  ||
                          (w_sel_dmacfg && (w_dma_self_hit || i_dmacfg_ready)) ||
                          (w_sel_timer && i_timer_ready)  ||
                          (w_sel_uart  && i_uart_ready)   ||
                          (w_sel_gpio  && i_gpio_ready)   ||
                          (w_sel_crc   && i_crc_ready)    ||
                          (w_sel_spi   && i_spi_ready)    ||
                          (w_sel_sys   && i_sys_ready)    ||
                          w_sel_none;

    wire [31:0] w_dslave_rdata =
        (w_sel_isram && !w_boot_prot_hit)   ? i_isram_rdata  :
        w_sel_dsram                         ? i_dsram_rdata  :
        w_sel_accel                         ? i_accel_rdata  :
        (w_sel_dmacfg && !w_dma_self_hit)   ? i_dmacfg_rdata :
        w_sel_timer                         ? i_timer_rdata  :
        w_sel_uart                          ? i_uart_rdata   :
        w_sel_gpio                          ? i_gpio_rdata   :
        w_sel_crc                           ? i_crc_rdata    :
        w_sel_spi                           ? i_spi_rdata    :
        w_sel_sys                           ? i_sys_rdata    : 32'd0;

    always @(*) begin : p_dbus_rsp
        o_dmem_ready = 1'b0;
        o_dmem_rdata = 32'd0;
        o_dma_ready  = 1'b0;
        o_dma_rdata  = 32'd0;
        if (reg_d_state == LP_D_RESP) begin
            if (reg_d_master == 1'b0) begin
                o_dmem_ready = 1'b1;
                o_dmem_rdata = reg_d_rdata;
            end else begin
                o_dma_ready  = 1'b1;
                o_dma_rdata  = reg_d_rdata;
            end
        end
    end

    always @(posedge i_clk or negedge i_resetn) begin : p_dbus_fsm
        if (!i_resetn) begin
            reg_d_state      <= LP_D_IDLE;
            reg_d_master     <= 1'b0;
            reg_d_addr       <= 32'd0;
            reg_d_we         <= 1'b0;
            reg_d_be         <= 4'd0;
            reg_d_wdata      <= 32'd0;
            reg_d_rdata      <= 32'd0;
            o_boot_lock_viol <= 1'b0;
        end else begin
            o_boot_lock_viol <= 1'b0;

            case (reg_d_state)
                LP_D_IDLE: begin
                    if (i_dmem_req) begin
                        reg_d_master <= 1'b0;
                        reg_d_addr   <= i_dmem_addr;
                        reg_d_we     <= i_dmem_we;
                        reg_d_be     <= i_dmem_be;
                        reg_d_wdata  <= i_dmem_wdata;
                        reg_d_state  <= LP_D_WAIT;
                    end else if (i_dma_req) begin
                        reg_d_master <= 1'b1;
                        reg_d_addr   <= i_dma_addr;
                        reg_d_we     <= i_dma_we;
                        reg_d_be     <= i_dma_be;
                        reg_d_wdata  <= i_dma_wdata;
                        reg_d_state  <= LP_D_WAIT;
                    end
                end

                LP_D_WAIT: begin
                    if (w_boot_prot_hit) begin
                        o_boot_lock_viol <= 1'b1;
                    end
                    if (w_dslave_ready) begin
                        reg_d_rdata <= w_dslave_rdata;
                        reg_d_state <= LP_D_RESP;
                    end
                end

                LP_D_RESP: begin
                    reg_d_state <= LP_D_IDLE;
                end

                default: reg_d_state <= LP_D_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
