// =============================================================================
// Module      : tb_soc_uvm_top
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Top-level UVM testbench instantiating soc_top #(.PR_UART_CLKS_PER_BIT(16)),
//               binding soc_sva assertions, connecting soc_pin_if and passive
//               white-box soc_tap_if, handling backdoor firmware preload via
//               +FW_HEX=... or dynamic reload handshake, and launching run_test().
// =============================================================================
`timescale 1ns / 1ps

module tb_soc_uvm_top;
    import uvm_pkg::*;
    import soc_uvm_pkg::*;
    `include "uvm_macros.svh"

    localparam integer PR_CLKS_PER_BIT = 16;
    localparam real    CLK_PERIOD      = 10.0; // 100 MHz

    // System clock generation
    logic clk;
    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD / 2.0) clk = ~clk;
    end

    // Interfaces
    soc_pin_if pin_if (.clk(clk));
    soc_tap_if tap_if (.clk(clk), .resetn(pin_if.resetn));

    // =========================================================================
    // DUT Instantiation: Dual-Core RV32I SoC
    // =========================================================================
    soc_top #(
        .PR_UART_CLKS_PER_BIT (PR_CLKS_PER_BIT)
    ) u_soc_top (
        .i_clk      (clk),
        .i_resetn   (pin_if.resetn),
        .i_uart_rxd (pin_if.i_uart_rxd),
        .o_uart_txd (pin_if.o_uart_txd),
        .i_gpio_in  (pin_if.i_gpio_in),
        .o_gpio_out (pin_if.o_gpio_out),
        .o_gpio_oe  (pin_if.o_gpio_oe),
        .o_spi_sclk (pin_if.o_spi_sclk),
        .o_spi_mosi (pin_if.o_spi_mosi),
        .i_spi_miso (pin_if.i_spi_miso),
        .o_spi_cs_n (pin_if.o_spi_cs_n),
        .o_wdt_rst  (pin_if.o_wdt_rst)
    );

    // =========================================================================
    // Bind SVA Assertions to soc_top (all 5 properties from SOC_SPEC_FOR_UVM §5.3)
    // =========================================================================
    bind soc_top soc_sva u_soc_sva (
        .i_clk           (i_clk),
        .i_resetn        (i_resetn),

        .boot_lock       (w_boot_lock),
        .boot_prot_hit   (u_bus.w_boot_prot_hit),
        .boot_lock_viol  (w_boot_lock_viol),
        .d_state         (u_bus.reg_d_state),
        .isram_req       (w_isram_req),
        .isram_we        (w_isram_we),
        .isram_addr      (w_isram_addr),

        .wdt_en          (u_sysctrl.reg_wdt_en),
        .wdt_cnt         (u_sysctrl.reg_wdt_cnt),
        .wdt_rst         (w_wdt_rst),
        .wdt_expired     (u_sysctrl.reg_wdt_expired),
        .core1_en        (u_sysctrl.reg_core1_en),
        .core1_rst       (w_core1_rst),

        .cpu0_imem_ready (w_cpu0_imem_ready),
        .cpu0_dmem_req   (w_cpu0_dmem_req),
        .cpu0_dmem_we    (w_cpu0_dmem_we),
        .cpu0_dmem_be    (w_cpu0_dmem_be),
        .cpu0_dmem_addr  (w_cpu0_dmem_addr),
        .cpu0_dmem_wdata (w_cpu0_dmem_wdata),
        .cpu0_dmem_ready (w_cpu0_dmem_ready),

        .cpu1_imem_req   (w_cpu1_imem_req),
        .cpu1_imem_ready (w_cpu1_imem_ready),
        .cpu1_dmem_req   (w_cpu1_dmem_req),
        .cpu1_dmem_we    (w_cpu1_dmem_we),
        .cpu1_dmem_be    (w_cpu1_dmem_be),
        .cpu1_dmem_addr  (w_cpu1_dmem_addr),
        .cpu1_dmem_wdata (w_cpu1_dmem_wdata),
        .cpu1_dmem_ready (w_cpu1_dmem_ready),

        .dma_req         (w_dma_m_req),
        .dma_we          (w_dma_m_we),
        .dma_be          (w_dma_m_be),
        .dma_addr        (w_dma_m_addr),
        .dma_wdata       (w_dma_m_wdata),
        .dma_ready       (w_dma_m_ready),

        .d_grant_valid   (u_bus.w_grant_valid),
        .d_grant_id      (u_bus.w_grant_id)
    );

    // =========================================================================
    // Passive White-Box Tap Wiring (Zero DUT RTL Modifications)
    // =========================================================================
    // System Bus Data/MMIO channel
    assign tap_if.d_state         = u_soc_top.u_bus.reg_d_state;
    assign tap_if.d_master        = u_soc_top.u_bus.reg_d_master;
    assign tap_if.d_rr_ptr        = u_soc_top.u_bus.reg_d_rr_ptr;
    assign tap_if.d_drop          = u_soc_top.u_bus.reg_d_drop;
    assign tap_if.d_addr          = u_soc_top.u_bus.reg_d_addr;
    assign tap_if.d_we            = u_soc_top.u_bus.reg_d_we;
    assign tap_if.d_be            = u_soc_top.u_bus.reg_d_be;
    assign tap_if.d_wdata         = u_soc_top.u_bus.reg_d_wdata;
    assign tap_if.d_rdata         = u_soc_top.u_bus.w_dslave_rdata;
    assign tap_if.d_slave_ready   = u_soc_top.u_bus.w_dslave_ready;
    assign tap_if.d_grant_valid   = u_soc_top.u_bus.w_grant_valid;
    assign tap_if.d_grant_id      = u_soc_top.u_bus.w_grant_id;
    assign tap_if.d_boot_prot_hit = u_soc_top.u_bus.w_boot_prot_hit;
    assign tap_if.d_dma_self_hit  = u_soc_top.u_bus.w_dma_self_hit;

    assign tap_if.dmem0_req       = u_soc_top.w_cpu0_dmem_req;
    assign tap_if.dmem1_req       = u_soc_top.w_cpu1_dmem_req;
    assign tap_if.dma_req         = u_soc_top.w_dma_m_req;
    assign tap_if.dmem0_ready     = u_soc_top.w_cpu0_dmem_ready;
    assign tap_if.dmem1_ready     = u_soc_top.w_cpu1_dmem_ready;
    assign tap_if.dma_ready       = u_soc_top.w_dma_m_ready;

    // System Bus I-SRAM & D-SRAM channels
    assign tap_if.isram_state     = u_soc_top.u_bus.reg_isram_state;
    assign tap_if.imem0_req       = u_soc_top.w_cpu0_imem_req;
    assign tap_if.imem1_req       = u_soc_top.w_cpu1_imem_req;
    assign tap_if.imem0_ready     = u_soc_top.w_cpu0_imem_ready;
    assign tap_if.imem1_ready     = u_soc_top.w_cpu1_imem_ready;

    assign tap_if.isram_req       = u_soc_top.w_isram_req;
    assign tap_if.isram_we        = u_soc_top.w_isram_we;
    assign tap_if.isram_be        = u_soc_top.w_isram_be;
    assign tap_if.isram_addr      = u_soc_top.w_isram_addr;
    assign tap_if.isram_ready     = u_soc_top.w_isram_ready;

    assign tap_if.dsram_req       = u_soc_top.w_dsram_req;
    assign tap_if.dsram_we        = u_soc_top.w_dsram_we;
    assign tap_if.dsram_be        = u_soc_top.w_dsram_be;
    assign tap_if.dsram_addr      = u_soc_top.w_dsram_addr;
    assign tap_if.dsram_ready     = u_soc_top.w_dsram_ready;

    // CPU0 pipeline & hazard tap
    assign tap_if.cpu0_ifid_valid  = u_soc_top.u_cpu0.reg_ifid_valid;
    assign tap_if.cpu0_idex_valid  = u_soc_top.u_cpu0.reg_idex_valid;
    assign tap_if.cpu0_exmem_valid = u_soc_top.u_cpu0.reg_exmem_valid;
    assign tap_if.cpu0_memwb_valid = u_soc_top.u_cpu0.reg_memwb_valid;
    assign tap_if.cpu0_pc          = u_soc_top.u_cpu0.reg_pc;
    assign tap_if.cpu0_ifid_instr  = u_soc_top.u_cpu0.reg_ifid_instr;
    assign tap_if.cpu0_opcode      = u_soc_top.u_cpu0.w_opcode;
    assign tap_if.cpu0_funct3      = u_soc_top.u_cpu0.w_funct3;
    assign tap_if.cpu0_idex_funct3 = u_soc_top.u_cpu0.reg_idex_funct3;
    assign tap_if.cpu0_funct7_5    = u_soc_top.u_cpu0.w_funct7_5;
    assign tap_if.cpu0_fwd_exmem   = u_soc_top.u_cpu0.w_fwd_a_exmem || u_soc_top.u_cpu0.w_fwd_b_exmem;
    assign tap_if.cpu0_fwd_memwb   = u_soc_top.u_cpu0.w_fwd_a_memwb || u_soc_top.u_cpu0.w_fwd_b_memwb;
    assign tap_if.cpu0_wb_id_bypass =
        u_soc_top.u_cpu0.u_regfile.i_wb_we &&
        (u_soc_top.u_cpu0.u_regfile.i_wb_addr != 5'd0) &&
        ((u_soc_top.u_cpu0.u_regfile.i_wb_addr == u_soc_top.u_cpu0.u_regfile.i_rs1_addr) ||
         (u_soc_top.u_cpu0.u_regfile.i_wb_addr == u_soc_top.u_cpu0.u_regfile.i_rs2_addr));
    assign tap_if.cpu0_load_use      = u_soc_top.u_cpu0.w_load_use;
    assign tap_if.cpu0_br_taken      = u_soc_top.u_cpu0.w_br_taken;
    assign tap_if.cpu0_idex_branch   = u_soc_top.u_cpu0.reg_idex_branch;
    assign tap_if.cpu0_idex_jump     = u_soc_top.u_cpu0.reg_idex_jump;
    assign tap_if.cpu0_exmem_memop   = u_soc_top.u_cpu0.reg_exmem_valid &&
                                       (u_soc_top.u_cpu0.reg_exmem_memread || u_soc_top.u_cpu0.reg_exmem_memwrite);
    assign tap_if.cpu0_instr_retired = u_soc_top.w_instr_retired0;

    // CPU1 pipeline & hazard tap
    assign tap_if.cpu1_ifid_valid  = u_soc_top.u_cpu1.reg_ifid_valid;
    assign tap_if.cpu1_idex_valid  = u_soc_top.u_cpu1.reg_idex_valid;
    assign tap_if.cpu1_exmem_valid = u_soc_top.u_cpu1.reg_exmem_valid;
    assign tap_if.cpu1_memwb_valid = u_soc_top.u_cpu1.reg_memwb_valid;
    assign tap_if.cpu1_pc          = u_soc_top.u_cpu1.reg_pc;
    assign tap_if.cpu1_opcode      = u_soc_top.u_cpu1.w_opcode;
    assign tap_if.cpu1_funct3      = u_soc_top.u_cpu1.w_funct3;
    assign tap_if.cpu1_idex_funct3 = u_soc_top.u_cpu1.reg_idex_funct3;
    assign tap_if.cpu1_funct7_5    = u_soc_top.u_cpu1.w_funct7_5;
    assign tap_if.cpu1_fwd_exmem   = u_soc_top.u_cpu1.w_fwd_a_exmem || u_soc_top.u_cpu1.w_fwd_b_exmem;
    assign tap_if.cpu1_fwd_memwb   = u_soc_top.u_cpu1.w_fwd_a_memwb || u_soc_top.u_cpu1.w_fwd_b_memwb;
    assign tap_if.cpu1_wb_id_bypass =
        u_soc_top.u_cpu1.u_regfile.i_wb_we &&
        (u_soc_top.u_cpu1.u_regfile.i_wb_addr != 5'd0) &&
        ((u_soc_top.u_cpu1.u_regfile.i_wb_addr == u_soc_top.u_cpu1.u_regfile.i_rs1_addr) ||
         (u_soc_top.u_cpu1.u_regfile.i_wb_addr == u_soc_top.u_cpu1.u_regfile.i_rs2_addr));
    assign tap_if.cpu1_load_use      = u_soc_top.u_cpu1.w_load_use;
    assign tap_if.cpu1_br_taken      = u_soc_top.u_cpu1.w_br_taken;
    assign tap_if.cpu1_idex_branch   = u_soc_top.u_cpu1.reg_idex_branch;
    assign tap_if.cpu1_idex_jump     = u_soc_top.u_cpu1.reg_idex_jump;
    assign tap_if.cpu1_exmem_memop   = u_soc_top.u_cpu1.reg_exmem_valid &&
                                       (u_soc_top.u_cpu1.reg_exmem_memread || u_soc_top.u_cpu1.reg_exmem_memwrite);
    assign tap_if.cpu1_instr_retired = u_soc_top.w_instr_retired1;

    // SysCtrl / Security / Watchdog / SMP tap
    assign tap_if.boot_lock            = u_soc_top.w_boot_lock;
    assign tap_if.boot_viol            = u_soc_top.u_sysctrl.reg_boot_viol;
    assign tap_if.boot_lock_viol_pulse = u_soc_top.w_boot_lock_viol;
    assign tap_if.wdt_rst              = u_soc_top.w_wdt_rst;
    assign tap_if.wdt_en               = u_soc_top.u_sysctrl.reg_wdt_en;
    assign tap_if.wdt_expired          = u_soc_top.u_sysctrl.reg_wdt_expired;
    assign tap_if.wdt_expiring         = u_soc_top.u_sysctrl.reg_wdt_en &&
                                         (u_soc_top.u_sysctrl.reg_wdt_cnt == 32'd0);
    assign tap_if.core1_en             = u_soc_top.u_sysctrl.reg_core1_en;
    assign tap_if.core1_rst            = u_soc_top.w_core1_rst;
    assign tap_if.core1_rst_pulse      = u_soc_top.u_sysctrl.reg_core1_rst_pulse;
    assign tap_if.core1_boot_pc        = u_soc_top.w_core1_boot_pc;
    assign tap_if.spinlock_locked      = u_soc_top.u_sysctrl.reg_spinlock_locked;
    assign tap_if.spinlock_owner       = u_soc_top.u_sysctrl.reg_spinlock_owner;
    assign tap_if.mbox_0to1_valid      = u_soc_top.u_sysctrl.reg_mbox_0to1_valid;
    assign tap_if.mbox_1to0_valid      = u_soc_top.u_sysctrl.reg_mbox_1to0_valid;
    assign tap_if.mcycle               = u_soc_top.u_sysctrl.reg_mcycle;
    assign tap_if.minstret0            = u_soc_top.u_sysctrl.reg_minstret;
    assign tap_if.minstret1            = u_soc_top.u_sysctrl.reg_minstret1;

    // DMA tap
    assign tap_if.dma_busy      = u_soc_top.u_dma.w_busy;
    assign tap_if.dma_done      = u_soc_top.u_dma.reg_done;
    assign tap_if.dma_src_inc   = u_soc_top.u_dma.reg_src_inc;
    assign tap_if.dma_dst_inc   = u_soc_top.u_dma.reg_dst_inc;
    assign tap_if.dma_len_words = u_soc_top.u_dma.reg_len_words;

    // Mini-NPU tap
    assign tap_if.accel_busy        = u_soc_top.u_accel.w_accel_busy;
    assign tap_if.accel_done_sticky = u_soc_top.u_accel.reg_done_sticky;
    assign tap_if.accel_relu_en     = u_soc_top.u_accel.reg_relu_en;
    assign tap_if.accel_clamp8_en   = u_soc_top.u_accel.reg_clamp8_en;
    assign tap_if.accel_shift       = u_soc_top.u_accel.reg_shift;
    assign tap_if.accel_idx_r       = u_soc_top.u_accel.reg_idx_r;
    assign tap_if.accel_res_col     = u_soc_top.u_accel.w_res_col;
    assign tap_if.accel_post_clamp  = u_soc_top.u_accel.w_post_clamp;

    // SPI, CRC32 & UART internal tap
    assign tap_if.spi_en       = u_soc_top.u_spi.reg_en;
    assign tap_if.spi_cpol     = u_soc_top.u_spi.reg_cpol;
    assign tap_if.spi_cpha     = u_soc_top.u_spi.reg_cpha;
    assign tap_if.spi_cs_auto  = u_soc_top.u_spi.reg_cs_auto;
    assign tap_if.spi_busy     = u_soc_top.u_spi.w_busy;
    assign tap_if.spi_rx_valid = u_soc_top.u_spi.reg_rx_valid;
    assign tap_if.spi_clkdiv   = u_soc_top.u_spi.reg_clkdiv;
    assign tap_if.spi_rx_data  = u_soc_top.u_spi.reg_rx_data;

    assign tap_if.crc_raw      = u_soc_top.u_crc.reg_crc;
    assign tap_if.uart_en      = u_soc_top.u_uart.reg_en;

    // Synchronous mirror of D-SRAM performance counter slots (0x1300..0x1308)
    always @(posedge clk) begin
        tap_if.dsram_mcycle    <= u_soc_top.u_dsram_ctrl.u_sram_macro.mem[10'h0C0];
        tap_if.dsram_minstret0 <= u_soc_top.u_dsram_ctrl.u_sram_macro.mem[10'h0C1];
        tap_if.dsram_minstret1 <= u_soc_top.u_dsram_ctrl.u_sram_macro.mem[10'h0C2];
    end

    // =========================================================================
    // Backdoor I-SRAM Firmware Reload Service (driven by UVM tests via pin_if)
    // =========================================================================
    always @(pin_if.ev_reload_isram) begin
        if (pin_if.clear_sram_on_load) begin
            for (int k = 0; k < 1024; k++) begin
                u_soc_top.u_isram_ctrl.u_sram_macro.mem[k] = 32'h0000_0000;
                u_soc_top.u_dsram_ctrl.u_sram_macro.mem[k] = 32'h0000_0000;
            end
        end
        $readmemh(pin_if.reload_hex_path, u_soc_top.u_isram_ctrl.u_sram_macro.mem);
        pin_if.reload_done_flag = 1'b1;
    end

    // =========================================================================
    // Initial Preload (optional +FW_HEX=), Config DB Registration & run_test()
    // =========================================================================
    initial begin
        string init_fw_hex;

        if ($test$plusargs("DUMP_VCD")) begin
            $dumpfile("logs/soc_uvm.vcd");
            $dumpvars(0, tb_soc_uvm_top.u_soc_top);
        end

        if ($value$plusargs("FW_HEX=%s", init_fw_hex)) begin
            $display("[TB_UVM_TOP] Initial +FW_HEX preload: %s", init_fw_hex);
            $readmemh(init_fw_hex, u_soc_top.u_isram_ctrl.u_sram_macro.mem);
        end

        uvm_config_db#(virtual soc_pin_if)::set(null, "*", "pin_vif", pin_if);
        uvm_config_db#(virtual soc_tap_if)::set(null, "*", "tap_vif", tap_if);

        run_test();
    end

endmodule
