// =============================================================================
// Module      : soc_sva
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : SystemVerilog Assertions (SVA) bound to soc_top implementing
//               all 5 architectural properties from SOC_SPEC_FOR_UVM.md §5.3:
//                 1. ast_boot_lock_immutability (+ one-way lock stickiness)
//                 2. ast_wdt_one_cycle_pulse_and_park_core1
//                 3. ast_dmem_dma_handshake_stability (CPU0, CPU1, DMA + soft-rst)
//                 4. ast_core1_reset_isolation
//                 5. ast_rr_zero_starvation (3-master Data/MMIO fairness)
// =============================================================================
`timescale 1ns / 1ps

module soc_sva (
    input logic        i_clk,
    input logic        i_resetn,

    // Boot-Lock & I-SRAM signals
    input logic        boot_lock,
    input logic        boot_prot_hit,
    input logic        boot_lock_viol,
    input logic [1:0]  d_state,
    input logic        isram_req,
    input logic        isram_we,
    input logic [11:0] isram_addr,

    // Watchdog & Core 1 lifecycle signals
    input logic        wdt_en,
    input logic [31:0] wdt_cnt,
    input logic        wdt_rst,
    input logic        wdt_expired,
    input logic        core1_en,
    input logic        core1_rst,

    // CPU0 / CPU1 / DMA handshake signals
    input logic        cpu0_imem_ready,
    input logic        cpu0_dmem_req,
    input logic        cpu0_dmem_we,
    input logic [3:0]  cpu0_dmem_be,
    input logic [31:0] cpu0_dmem_addr,
    input logic [31:0] cpu0_dmem_wdata,
    input logic        cpu0_dmem_ready,

    input logic        cpu1_imem_req,
    input logic        cpu1_imem_ready,
    input logic        cpu1_dmem_req,
    input logic        cpu1_dmem_we,
    input logic [3:0]  cpu1_dmem_be,
    input logic [31:0] cpu1_dmem_addr,
    input logic [31:0] cpu1_dmem_wdata,
    input logic        cpu1_dmem_ready,

    input logic        dma_req,
    input logic        dma_we,
    input logic [3:0]  dma_be,
    input logic [31:0] dma_addr,
    input logic [31:0] dma_wdata,
    input logic        dma_ready,

    // Bus Round-Robin grant signals
    input logic        d_grant_valid,
    input logic [1:0]  d_grant_id
);

    localparam logic [1:0] LP_D_IDLE = 2'd0;
    localparam logic [1:0] LP_D_WAIT = 2'd1;
    localparam logic [1:0] LP_M_CPU0 = 2'd0;
    localparam logic [1:0] LP_M_CPU1 = 2'd1;
    localparam logic [1:0] LP_M_DMA  = 2'd2;

    // =========================================================================
    // 1. Boot-Lock Immutability & Violation Signaling
    // =========================================================================
    // 1a. Once BOOT_LOCK is set, it remains 1 until asynchronous hard reset.
    property p_boot_lock_sticky;
        @(posedge i_clk) disable iff (!i_resetn)
        boot_lock |=> boot_lock;
    endproperty
    ast_boot_lock_sticky: assert property (p_boot_lock_sticky)
        else $error("[SVA][BOOT_LOCK] BOOT_LOCK cleared without hard reset!");

    // 1b. No write to Boot Region (0x000..0x1FF) may assert o_isram_we when locked.
    property p_boot_lock_no_isram_we;
        @(posedge i_clk) disable iff (!i_resetn)
        (boot_lock && isram_req && isram_we) |-> (isram_addr[11:9] != 3'b000);
    endproperty
    ast_boot_lock_no_isram_we: assert property (p_boot_lock_no_isram_we)
        else $error("[SVA][BOOT_LOCK] Illegal I-SRAM write to boot addr 0x%03x while locked!", isram_addr);

    // 1c. Blocked boot-region write in LP_D_WAIT must keep isram_we low and
    //     assert o_boot_lock_viol on the next cycle.
    property p_boot_lock_immutability;
        @(posedge i_clk) disable iff (!i_resetn)
        ((d_state == LP_D_WAIT) && boot_prot_hit) |-> (!isram_we) ##1 boot_lock_viol;
    endproperty
    ast_boot_lock_immutability: assert property (p_boot_lock_immutability)
        else $error("[SVA][BOOT_LOCK] Boot protection hit did not suppress isram_we or raise boot_lock_viol!");

    cov_boot_lock_viol: cover property (
        @(posedge i_clk) disable iff (!i_resetn)
        ((d_state == LP_D_WAIT) && boot_prot_hit) ##1 boot_lock_viol
    );

    // =========================================================================
    // 2. One-Cycle Watchdog Reset Pulse & Park Core 1
    // =========================================================================
    property p_wdt_one_cycle_pulse_and_park_core1;
        @(posedge i_clk) disable iff (!i_resetn)
        (wdt_en && (wdt_cnt == 32'd0))
        |=> (wdt_rst && !core1_en && wdt_expired) ##1 (!wdt_rst);
    endproperty
    ast_wdt_one_cycle_pulse_and_park_core1: assert property (p_wdt_one_cycle_pulse_and_park_core1)
        else $error("[SVA][WDT] Watchdog expiry must produce 1-cycle o_wdt_rst pulse and park core1_en=0!");

    property p_wdt_pulse_max_one_cycle;
        @(posedge i_clk) disable iff (!i_resetn)
        wdt_rst |=> !wdt_rst;
    endproperty
    ast_wdt_pulse_max_one_cycle: assert property (p_wdt_pulse_max_one_cycle)
        else $error("[SVA][WDT] o_wdt_rst asserted for >1 cycle!");

    cov_wdt_rst_pulse: cover property (
        @(posedge i_clk) disable iff (!i_resetn)
        (wdt_en && (wdt_cnt == 32'd0)) ##1 wdt_rst ##1 !wdt_rst
    );

    // =========================================================================
    // 3. Handshake Stability (CPU0 D-Bus, CPU1 D-Bus, DMA) + Soft-Reset Exception
    // =========================================================================
    property p_dmem0_handshake_stability;
        @(posedge i_clk) disable iff (!i_resetn)
        (cpu0_dmem_req && !cpu0_dmem_ready && !wdt_rst)
        |=> (wdt_rst ||
             (cpu0_dmem_req &&
              $stable(cpu0_dmem_we) &&
              $stable(cpu0_dmem_be) &&
              $stable(cpu0_dmem_addr) &&
              $stable(cpu0_dmem_wdata)));
    endproperty
    ast_dmem0_handshake_stability: assert property (p_dmem0_handshake_stability)
        else $error("[SVA][BUS] CPU0 D-Bus request/payload changed before ready without soft reset!");

    property p_dmem1_handshake_stability;
        @(posedge i_clk) disable iff (!i_resetn)
        (cpu1_dmem_req && !cpu1_dmem_ready && !core1_rst)
        |=> (core1_rst ||
             (cpu1_dmem_req &&
              $stable(cpu1_dmem_we) &&
              $stable(cpu1_dmem_be) &&
              $stable(cpu1_dmem_addr) &&
              $stable(cpu1_dmem_wdata)));
    endproperty
    ast_dmem1_handshake_stability: assert property (p_dmem1_handshake_stability)
        else $error("[SVA][BUS] CPU1 D-Bus request/payload changed before ready without soft reset!");

    property p_dma_handshake_stability;
        @(posedge i_clk) disable iff (!i_resetn)
        (dma_req && !dma_ready && !wdt_rst)
        |=> (wdt_rst ||
             (dma_req &&
              $stable(dma_we) &&
              $stable(dma_be) &&
              $stable(dma_addr) &&
              $stable(dma_wdata)));
    endproperty
    ast_dmem_dma_handshake_stability: assert property (p_dma_handshake_stability)
        else $error("[SVA][BUS] DMA request/payload changed before ready without soft reset!");

    // Orphan ready suppression on soft reset
    property p_soft_rst_suppress_orphan_ready;
        @(posedge i_clk) disable iff (!i_resetn)
        (wdt_rst   |-> (!cpu0_dmem_ready && !cpu0_imem_ready && !dma_ready)) and
        (core1_rst |-> (!cpu1_dmem_ready && !cpu1_imem_ready));
    endproperty
    ast_soft_rst_suppress_orphan_ready: assert property (p_soft_rst_suppress_orphan_ready)
        else $error("[SVA][BUS] Orphan ready leaked to soft-reset master!");

    // =========================================================================
    // 4. Core 1 Reset Isolation
    // =========================================================================
    property p_core1_reset_isolation;
        @(posedge i_clk) disable iff (!i_resetn)
        (!core1_en || core1_rst) |-> (!cpu1_imem_req && !cpu1_dmem_req);
    endproperty
    ast_core1_reset_isolation: assert property (p_core1_reset_isolation)
        else $error("[SVA][SMP] Core 1 issued bus request while core1_en=0 or core1_rst=1!");

    // =========================================================================
    // 5. Round-Robin Zero Starvation (Data/MMIO 3-Master Arbiter)
    // =========================================================================
    // Count consecutive bus grants won by OTHER masters while a master holds req=1.
    // Fair 3-master RR guarantees every contending master wins within at most
    // 3 consecutive turns (i.e., <= 2 consecutive losses).
    logic [2:0] wait_grants_cpu0;
    logic [2:0] wait_grants_cpu1;
    logic [2:0] wait_grants_dma;

    wire w_d_grant_evt = (d_state == LP_D_IDLE) && d_grant_valid;

    always_ff @(posedge i_clk or negedge i_resetn) begin
        if (!i_resetn) begin
            wait_grants_cpu0 <= 3'd0;
            wait_grants_cpu1 <= 3'd0;
            wait_grants_dma  <= 3'd0;
        end else begin
            // CPU0 wait-turn tracker
            if (!cpu0_dmem_req || wdt_rst) begin
                wait_grants_cpu0 <= 3'd0;
            end else if (w_d_grant_evt) begin
                if (d_grant_id == LP_M_CPU0) wait_grants_cpu0 <= 3'd0;
                else                         wait_grants_cpu0 <= wait_grants_cpu0 + 3'd1;
            end

            // CPU1 wait-turn tracker
            if (!cpu1_dmem_req || core1_rst) begin
                wait_grants_cpu1 <= 3'd0;
            end else if (w_d_grant_evt) begin
                if (d_grant_id == LP_M_CPU1) wait_grants_cpu1 <= 3'd0;
                else                         wait_grants_cpu1 <= wait_grants_cpu1 + 3'd1;
            end

            // DMA wait-turn tracker
            if (!dma_req || wdt_rst) begin
                wait_grants_dma <= 3'd0;
            end else if (w_d_grant_evt) begin
                if (d_grant_id == LP_M_DMA)  wait_grants_dma <= 3'd0;
                else                         wait_grants_dma <= wait_grants_dma + 3'd1;
            end
        end
    end

    property p_rr_zero_starvation;
        @(posedge i_clk) disable iff (!i_resetn)
        (wait_grants_cpu0 <= 3'd2) &&
        (wait_grants_cpu1 <= 3'd2) &&
        (wait_grants_dma  <= 3'd2);
    endproperty
    ast_rr_zero_starvation: assert property (p_rr_zero_starvation)
        else $error("[SVA][RR] Starvation detected! wait_grants cpu0=%0d cpu1=%0d dma=%0d",
                    wait_grants_cpu0, wait_grants_cpu1, wait_grants_dma);

    cov_rr_2way_cpu_contend: cover property (
        @(posedge i_clk) disable iff (!i_resetn)
        w_d_grant_evt && cpu0_dmem_req && cpu1_dmem_req
    );

    cov_rr_3way_contend: cover property (
        @(posedge i_clk) disable iff (!i_resetn)
        w_d_grant_evt && cpu0_dmem_req && cpu1_dmem_req && dma_req
    );

endmodule
