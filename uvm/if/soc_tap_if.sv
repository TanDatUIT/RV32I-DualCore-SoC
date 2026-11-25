// =============================================================================
// Interface   : soc_tap_if
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Passive white-box internal observation interface bound/wired
//               in tb_soc_uvm_top to u_soc_top internals without modifying DUT.
// =============================================================================
`timescale 1ns / 1ps

interface soc_tap_if (
    input logic clk,
    input logic resetn
);
    // -------------------------------------------------------------------------
    // System Bus Data/MMIO Channel (u_bus)
    // -------------------------------------------------------------------------
    logic [1:0]  d_state;
    logic [1:0]  d_master;
    logic [1:0]  d_rr_ptr;
    logic        d_drop;
    logic [31:0] d_addr;
    logic        d_we;
    logic [3:0]  d_be;
    logic [31:0] d_wdata;
    logic [31:0] d_rdata;
    logic        d_slave_ready;
    logic        d_grant_valid;
    logic [1:0]  d_grant_id;
    logic        d_boot_prot_hit;
    logic        d_dma_self_hit;

    // Master requests & ready lines
    logic        dmem0_req;
    logic        dmem1_req;
    logic        dma_req;
    logic        dmem0_ready;
    logic        dmem1_ready;
    logic        dma_ready;

    // -------------------------------------------------------------------------
    // System Bus I-SRAM & D-SRAM Channels
    // -------------------------------------------------------------------------
    logic [1:0]  isram_state;
    logic        imem0_req;
    logic        imem1_req;
    logic        imem0_ready;
    logic        imem1_ready;

    logic        isram_req;
    logic        isram_we;
    logic [3:0]  isram_be;
    logic [11:0] isram_addr;
    logic        isram_ready;

    logic        dsram_req;
    logic        dsram_we;
    logic [3:0]  dsram_be;
    logic [11:0] dsram_addr;
    logic        dsram_ready;

    // -------------------------------------------------------------------------
    // CPU0 Pipeline & Hazard Signals (u_cpu0)
    // -------------------------------------------------------------------------
    logic        cpu0_ifid_valid;
    logic        cpu0_idex_valid;
    logic        cpu0_exmem_valid;
    logic        cpu0_memwb_valid;
    logic [31:0] cpu0_pc;
    logic [31:0] cpu0_ifid_instr;
    logic [6:0]  cpu0_opcode;
    logic [2:0]  cpu0_funct3;
    logic [2:0]  cpu0_idex_funct3;
    logic        cpu0_funct7_5;
    logic        cpu0_fwd_exmem;
    logic        cpu0_fwd_memwb;
    logic        cpu0_wb_id_bypass;
    logic        cpu0_load_use;
    logic        cpu0_br_taken;
    logic        cpu0_idex_branch;
    logic        cpu0_idex_jump;
    logic        cpu0_exmem_memop;
    logic        cpu0_instr_retired;

    // -------------------------------------------------------------------------
    // CPU1 Pipeline & Hazard Signals (u_cpu1)
    // -------------------------------------------------------------------------
    logic        cpu1_ifid_valid;
    logic        cpu1_idex_valid;
    logic        cpu1_exmem_valid;
    logic        cpu1_memwb_valid;
    logic [31:0] cpu1_pc;
    logic [6:0]  cpu1_opcode;
    logic [2:0]  cpu1_funct3;
    logic [2:0]  cpu1_idex_funct3;
    logic        cpu1_funct7_5;
    logic        cpu1_fwd_exmem;
    logic        cpu1_fwd_memwb;
    logic        cpu1_wb_id_bypass;
    logic        cpu1_load_use;
    logic        cpu1_br_taken;
    logic        cpu1_idex_branch;
    logic        cpu1_idex_jump;
    logic        cpu1_exmem_memop;
    logic        cpu1_instr_retired;

    // -------------------------------------------------------------------------
    // SysCtrl / Security / Watchdog / SMP (u_sysctrl)
    // -------------------------------------------------------------------------
    logic        boot_lock;
    logic        boot_viol;
    logic        boot_lock_viol_pulse;
    logic        wdt_rst;
    logic        wdt_en;
    logic        wdt_expired;
    logic        wdt_expiring;
    logic        core1_en;
    logic        core1_rst;
    logic        core1_rst_pulse;
    logic [31:0] core1_boot_pc;
    logic        spinlock_locked;
    logic [1:0]  spinlock_owner;
    logic        mbox_0to1_valid;
    logic        mbox_1to0_valid;
    logic [31:0] mcycle;
    logic [31:0] minstret0;
    logic [31:0] minstret1;

    // -------------------------------------------------------------------------
    // DMA Controller (u_dma)
    // -------------------------------------------------------------------------
    logic        dma_busy;
    logic        dma_done;
    logic        dma_src_inc;
    logic        dma_dst_inc;
    logic [9:0]  dma_len_words;

    // -------------------------------------------------------------------------
    // Mini-NPU Accelerator (u_accel)
    // -------------------------------------------------------------------------
    logic        accel_busy;
    logic        accel_done_sticky;
    logic        accel_relu_en;
    logic        accel_clamp8_en;
    logic [3:0]  accel_shift;
    logic [3:0]  accel_idx_r;
    logic signed [19:0] accel_res_col;
    logic signed [19:0] accel_post_clamp;

    // -------------------------------------------------------------------------
    // SPI Master (u_spi) & HW CRC32 (u_crc) & UART (u_uart)
    // -------------------------------------------------------------------------
    logic        spi_en;
    logic        spi_cpol;
    logic        spi_cpha;
    logic        spi_cs_auto;
    logic        spi_busy;
    logic        spi_rx_valid;
    logic [7:0]  spi_clkdiv;
    logic [7:0]  spi_rx_data;

    logic [31:0] crc_raw;
    logic        uart_en;

    // -------------------------------------------------------------------------
    // D-SRAM Perf Counter Backdoor Mirrors (0x1300 / 0x1304 / 0x1308)
    // -------------------------------------------------------------------------
    logic [31:0] dsram_mcycle;
    logic [31:0] dsram_minstret0;
    logic [31:0] dsram_minstret1;

endinterface
