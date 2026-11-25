// =============================================================================
// Class       : sys_tap_monitor
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Passive white-box monitor observing soc_tap_if to publish
//               bus transactions, arbiter grants, I-Fetch events, RV32I
//               pipeline hazards, WDT pulses, and hard resets.
// =============================================================================
`ifndef SYS_TAP_MONITOR_SV
`define SYS_TAP_MONITOR_SV

class sys_tap_monitor extends uvm_monitor;
    `uvm_component_utils(sys_tap_monitor)

    soc_env_cfg        cfg;
    virtual soc_tap_if tap_vif;

    uvm_analysis_port #(bus_tap_item) ap;

    function new(string name = "sys_tap_monitor", uvm_component parent = null);
        super.new(name, parent);
        ap = new("ap", this);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("TAP_MON", "Failed to get soc_env_cfg from uvm_config_db")
        end
        tap_vif = cfg.tap_vif;
        if (tap_vif == null) begin
            `uvm_fatal("TAP_MON", "tap_vif handle in soc_env_cfg is null")
        end
    endfunction

    virtual task run_phase(uvm_phase phase);
        logic        prev_resetn;
        bus_tap_item tr;
        bus_tap_item pipe_tr;

        prev_resetn = 1'b0;
        pipe_tr     = bus_tap_item::type_id::create("pipe_tr");

        forever begin
            @(posedge tap_vif.clk);

            // Detect hard reset assertion/release
            if (tap_vif.resetn !== 1'b1) begin
                if (prev_resetn === 1'b1) begin
                    tr = bus_tap_item::type_id::create("hard_rst_tr");
                    tr.evt_type  = TAP_EVT_HARD_RST;
                    tr.timestamp = $time;
                    ap.write(tr);
                end
                prev_resetn = 1'b0;
                continue;
            end
            if (prev_resetn === 1'b0) begin
                tr = bus_tap_item::type_id::create("rst_rel_tr");
                tr.evt_type  = TAP_EVT_HARD_RST;
                tr.timestamp = $time;
                ap.write(tr);
                prev_resetn = 1'b1;
            end

            // 1. Watchdog Reset pulse observation
            if (tap_vif.wdt_rst === 1'b1) begin
                tr = bus_tap_item::type_id::create("wdt_rst_tr");
                tr.evt_type        = TAP_EVT_WDT_RST;
                tr.timestamp       = $time;
                tr.wdt_rst         = 1'b1;
                tr.core1_en        = tap_vif.core1_en;
                tr.dma_busy        = tap_vif.dma_busy;
                tr.spinlock_locked = tap_vif.spinlock_locked;
                tr.mbox_0to1_valid = tap_vif.mbox_0to1_valid;
                tr.mbox_1to0_valid = tap_vif.mbox_1to0_valid;
                ap.write(tr);
            end

            // 2. Data/MMIO 3-Master Round-Robin Grant event
            if ((tap_vif.d_state === 2'd0) && (tap_vif.d_grant_valid === 1'b1)) begin
                tr = bus_tap_item::type_id::create("dbus_grant_tr");
                tr.evt_type        = TAP_EVT_DBUS_GRANT;
                tr.timestamp       = $time;
                tr.master_id       = tap_vif.d_grant_id;
                tr.rr_winner       = tap_vif.d_grant_id;
                tr.dmem0_req       = tap_vif.dmem0_req;
                tr.dmem1_req       = tap_vif.dmem1_req;
                tr.dma_req         = tap_vif.dma_req;
                tr.spinlock_locked = tap_vif.spinlock_locked;
                tr.spinlock_owner  = tap_vif.spinlock_owner;
                tr.core1_en        = tap_vif.core1_en;
                ap.write(tr);
            end

            // 3. Data/MMIO Completed Slave Transfer (exact cycle slave responds)
            if ((tap_vif.d_state === 2'd1) && (tap_vif.d_slave_ready === 1'b1)) begin
                tr = bus_tap_item::type_id::create("dbus_xfer_tr");
                tr.evt_type         = TAP_EVT_DBUS_XFER;
                tr.timestamp        = $time;
                tr.master_id        = tap_vif.d_master;
                tr.addr             = tap_vif.d_addr;
                tr.we               = tap_vif.d_we;
                tr.be               = tap_vif.d_be;
                tr.wdata            = tap_vif.d_wdata;
                tr.rdata            = tap_vif.d_rdata;
                tr.boot_lock        = tap_vif.boot_lock;
                tr.boot_prot_hit    = tap_vif.d_boot_prot_hit;
                tr.dma_self_hit     = tap_vif.d_dma_self_hit;
                tr.wdt_rst          = tap_vif.wdt_rst;
                tr.wdt_expiring     = tap_vif.wdt_expiring;
                tr.d_drop           = tap_vif.d_drop;
                tr.dmem0_req        = tap_vif.dmem0_req;
                tr.dmem1_req        = tap_vif.dmem1_req;
                tr.dma_req          = tap_vif.dma_req;
                tr.imem0_req        = tap_vif.imem0_req;
                tr.imem1_req        = tap_vif.imem1_req;
                tr.isram_state      = tap_vif.isram_state;
                tr.spinlock_locked  = tap_vif.spinlock_locked;
                tr.spinlock_owner   = tap_vif.spinlock_owner;
                tr.core1_en         = tap_vif.core1_en;
                tr.mbox_0to1_valid  = tap_vif.mbox_0to1_valid;
                tr.mbox_1to0_valid  = tap_vif.mbox_1to0_valid;
                tr.dma_busy         = tap_vif.dma_busy;
                tr.dma_src_inc      = tap_vif.dma_src_inc;
                tr.dma_dst_inc      = tap_vif.dma_dst_inc;
                tr.dma_len_words    = tap_vif.dma_len_words;
                tr.accel_relu_en    = tap_vif.accel_relu_en;
                tr.accel_clamp8_en  = tap_vif.accel_clamp8_en;
                tr.accel_shift      = tap_vif.accel_shift;
                tr.accel_res_col    = tap_vif.accel_res_col;
                tr.accel_post_clamp = tap_vif.accel_post_clamp;
                ap.write(tr);
            end

            // 4. I-Fetch completion event (for dual-core I-SRAM contention)
            if ((tap_vif.imem0_ready === 1'b1) || (tap_vif.imem1_ready === 1'b1)) begin
                tr = bus_tap_item::type_id::create("ifetch_tr");
                tr.evt_type    = TAP_EVT_IFETCH;
                tr.timestamp   = $time;
                tr.master_id   = (tap_vif.imem1_ready === 1'b1) ? 2'd1 : 2'd0;
                tr.imem0_req   = tap_vif.imem0_req;
                tr.imem1_req   = tap_vif.imem1_req;
                tr.isram_state = tap_vif.isram_state;
                ap.write(tr);
            end

            // 5. CPU0 pipeline / hazard observation (reused item for zero-alloc speed)
            if (tap_vif.cpu0_ifid_valid === 1'b1 || tap_vif.cpu0_idex_valid === 1'b1) begin
                pipe_tr.evt_type     = TAP_EVT_CPU_PIPE;
                pipe_tr.timestamp    = $time;
                pipe_tr.cpu_id       = 1'b0;
                pipe_tr.opcode       = tap_vif.cpu0_opcode;
                pipe_tr.funct3       = tap_vif.cpu0_funct3;
                pipe_tr.idex_funct3  = tap_vif.cpu0_idex_funct3;
                pipe_tr.funct7_5     = tap_vif.cpu0_funct7_5;
                pipe_tr.fwd_exmem    = tap_vif.cpu0_fwd_exmem;
                pipe_tr.fwd_memwb    = tap_vif.cpu0_fwd_memwb;
                pipe_tr.wb_id_bypass = tap_vif.cpu0_wb_id_bypass;
                pipe_tr.load_use     = tap_vif.cpu0_load_use;
                pipe_tr.br_taken     = tap_vif.cpu0_br_taken;
                pipe_tr.idex_branch  = tap_vif.cpu0_idex_branch;
                pipe_tr.idex_jump    = tap_vif.cpu0_idex_jump;
                pipe_tr.exmem_memop  = tap_vif.cpu0_exmem_memop;
                ap.write(pipe_tr);
            end

            // 6. CPU1 pipeline / hazard observation
            if (tap_vif.cpu1_ifid_valid === 1'b1 || tap_vif.cpu1_idex_valid === 1'b1) begin
                pipe_tr.evt_type     = TAP_EVT_CPU_PIPE;
                pipe_tr.timestamp    = $time;
                pipe_tr.cpu_id       = 1'b1;
                pipe_tr.opcode       = tap_vif.cpu1_opcode;
                pipe_tr.funct3       = tap_vif.cpu1_funct3;
                pipe_tr.idex_funct3  = tap_vif.cpu1_idex_funct3;
                pipe_tr.funct7_5     = tap_vif.cpu1_funct7_5;
                pipe_tr.fwd_exmem    = tap_vif.cpu1_fwd_exmem;
                pipe_tr.fwd_memwb    = tap_vif.cpu1_fwd_memwb;
                pipe_tr.wb_id_bypass = tap_vif.cpu1_wb_id_bypass;
                pipe_tr.load_use     = tap_vif.cpu1_load_use;
                pipe_tr.br_taken     = tap_vif.cpu1_br_taken;
                pipe_tr.idex_branch  = tap_vif.cpu1_idex_branch;
                pipe_tr.idex_jump    = tap_vif.cpu1_idex_jump;
                pipe_tr.exmem_memop  = tap_vif.cpu1_exmem_memop;
                ap.write(pipe_tr);
            end
        end
    endtask
endclass

`endif
