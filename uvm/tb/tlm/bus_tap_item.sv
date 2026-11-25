// =============================================================================
// Class       : bus_tap_item
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : White-box event item emitted by sys_tap_monitor capturing
//               Data/MMIO bus transactions, SRAM/RMW events, RV32I pipeline
//               hazards, NPU post-processing, DMA bursts, WDT resets, and
//               Dual-Core SMP arbitration/IPC state.
// =============================================================================
`ifndef BUS_TAP_ITEM_SV
`define BUS_TAP_ITEM_SV

typedef enum logic [3:0] {
    TAP_EVT_DBUS_XFER  = 4'd0,
    TAP_EVT_DBUS_GRANT = 4'd1,
    TAP_EVT_IFETCH     = 4'd2,
    TAP_EVT_CPU_PIPE   = 4'd3,
    TAP_EVT_WDT_RST    = 4'd4,
    TAP_EVT_HARD_RST   = 4'd5
} tap_evt_e;

class bus_tap_item extends uvm_sequence_item;
    tap_evt_e     evt_type;
    time          timestamp;

    // Data/MMIO bus transaction fields
    logic [1:0]   master_id;      // 0=CPU0, 1=CPU1, 2=DMA
    logic [31:0]  addr;
    logic         we;
    logic [3:0]   be;
    logic [31:0]  wdata;
    logic [31:0]  rdata;
    logic         boot_lock;
    logic         boot_prot_hit;
    logic         dma_self_hit;
    logic         wdt_rst;
    logic         wdt_expiring;
    logic         d_drop;

    // Contention & arbitration snapshot
    logic         dmem0_req;
    logic         dmem1_req;
    logic         dma_req;
    logic         imem0_req;
    logic         imem1_req;
    logic [1:0]   isram_state;
    logic [1:0]   rr_winner;
    logic         spinlock_locked;
    logic [1:0]   spinlock_owner;
    logic         core1_en;
    logic         mbox_0to1_valid;
    logic         mbox_1to0_valid;

    // DMA snapshot
    logic         dma_busy;
    logic         dma_src_inc;
    logic         dma_dst_inc;
    logic [9:0]   dma_len_words;

    // NPU snapshot
    logic         accel_relu_en;
    logic         accel_clamp8_en;
    logic [3:0]   accel_shift;
    logic signed [19:0] accel_res_col;
    logic signed [19:0] accel_post_clamp;

    // CPU pipeline & hazard snapshot
    logic         cpu_id;         // 0=CPU0, 1=CPU1
    logic [6:0]   opcode;
    logic [2:0]   funct3;
    logic [2:0]   idex_funct3;
    logic         funct7_5;
    logic         fwd_exmem;
    logic         fwd_memwb;
    logic         wb_id_bypass;
    logic         load_use;
    logic         br_taken;
    logic         idex_branch;
    logic         idex_jump;
    logic         exmem_memop;

    `uvm_object_utils_begin(bus_tap_item)
        `uvm_field_enum(tap_evt_e, evt_type, UVM_ALL_ON)
        `uvm_field_int(master_id,       UVM_ALL_ON)
        `uvm_field_int(addr,            UVM_ALL_ON)
        `uvm_field_int(we,              UVM_ALL_ON)
        `uvm_field_int(be,              UVM_ALL_ON)
        `uvm_field_int(wdata,           UVM_ALL_ON)
        `uvm_field_int(rdata,           UVM_ALL_ON)
        `uvm_field_int(boot_lock,       UVM_ALL_ON)
        `uvm_field_int(boot_prot_hit,   UVM_ALL_ON)
        `uvm_field_int(wdt_rst,         UVM_ALL_ON)
        `uvm_field_int(core1_en,        UVM_ALL_ON)
        `uvm_field_int(spinlock_locked, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "bus_tap_item");
        super.new(name);
        evt_type        = TAP_EVT_DBUS_XFER;
        timestamp       = 0;
        master_id       = 2'd0;
        addr            = 32'd0;
        we              = 1'b0;
        be              = 4'hF;
        wdata           = 32'd0;
        rdata           = 32'd0;
        boot_lock       = 1'b0;
        boot_prot_hit   = 1'b0;
        dma_self_hit    = 1'b0;
        wdt_rst         = 1'b0;
        wdt_expiring    = 1'b0;
        d_drop          = 1'b0;
        dmem0_req       = 1'b0;
        dmem1_req       = 1'b0;
        dma_req         = 1'b0;
        imem0_req       = 1'b0;
        imem1_req       = 1'b0;
        isram_state     = 2'd0;
        rr_winner       = 2'd0;
        spinlock_locked = 1'b0;
        spinlock_owner  = 2'd0;
        core1_en        = 1'b0;
        mbox_0to1_valid = 1'b0;
        mbox_1to0_valid = 1'b0;
        dma_busy        = 1'b0;
        dma_src_inc     = 1'b1;
        dma_dst_inc     = 1'b1;
        dma_len_words   = 10'd0;
        accel_relu_en   = 1'b0;
        accel_clamp8_en = 1'b0;
        accel_shift     = 4'd0;
        accel_res_col   = 20'sd0;
        accel_post_clamp = 20'sd0;
        cpu_id          = 1'b0;
        opcode          = 7'd0;
        funct3          = 3'd0;
        idex_funct3     = 3'd0;
        funct7_5        = 1'b0;
        fwd_exmem       = 1'b0;
        fwd_memwb       = 1'b0;
        wb_id_bypass    = 1'b0;
        load_use        = 1'b0;
        br_taken        = 1'b0;
        idex_branch     = 1'b0;
        idex_jump       = 1'b0;
        exmem_memop     = 1'b0;
    endfunction

    virtual function string convert2string();
        return $sformatf("TAP[%s] M=%0d addr=0x%08x we=%0b be=%b wdata=0x%08x rdata=0x%08x @%0t",
                         evt_type.name(), master_id, addr, we, be, wdata, rdata, timestamp);
    endfunction
endclass

`endif
