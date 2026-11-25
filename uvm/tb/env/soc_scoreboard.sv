// =============================================================================
// Class       : soc_scoreboard
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Multi-domain UVM scoreboard with independent golden reference
//               models for:
//                 - IEEE 802.3 HW CRC-32 (0xEDB8_8320)
//                 - 4x4 INT8 Systolic Mini-NPU + ReLU / Shift / Clamp8
//                 - Dual-Core SMP (SOC_ID, HART_ID, SPINLOCK, MBOX_0TO1/1TO0,
//                   CORE1_CTRL, BOOT_LOCK, Watchdog park Core 1)
//                 - SPI loopback data integrity
//                 - GPIO failure signature (0xDE0x) instant error detection
//                 - UART Secure Bootloader protocol validation
// =============================================================================
`ifndef SOC_SCOREBOARD_SV
`define SOC_SCOREBOARD_SV

class soc_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(soc_scoreboard)

    soc_env_cfg cfg;

    // Analysis imps (declared once in soc_uvm_pkg.sv)
    uvm_analysis_imp_uart_tx #(uart_frame_item, soc_scoreboard) uart_tx_imp;
    uvm_analysis_imp_uart_rx #(uart_frame_item, soc_scoreboard) uart_rx_imp;
    uvm_analysis_imp_gpio    #(gpio_item,       soc_scoreboard) gpio_imp;
    uvm_analysis_imp_spi     #(spi_item,        soc_scoreboard) spi_imp;
    uvm_analysis_imp_tap     #(bus_tap_item,    soc_scoreboard) tap_imp;
    uvm_analysis_imp_boot    #(boot_tx_item,    soc_scoreboard) boot_imp;

    // -------------------------------------------------------------------------
    // Golden Reference Model State
    // -------------------------------------------------------------------------
    // 1. HW CRC-32 IEEE 802.3
    logic [31:0] ref_crc_raw;

    // 2. Mini-NPU 4x4 INT8 + Post-Proc
    logic signed [7:0]  ref_mat_a [0:15];
    logic signed [7:0]  ref_mat_b [0:15];
    logic signed [19:0] ref_mat_c [0:3][0:3];
    logic [3:0]         ref_idx_a;
    logic [3:0]         ref_idx_b;
    logic [3:0]         ref_idx_r;
    logic               ref_relu_en;
    logic [3:0]         ref_shift;
    logic               ref_clamp8_en;

    // 3. SysCtrl / SMP / Security / WDT
    logic        ref_boot_lock;
    logic        ref_boot_viol;
    logic        ref_core1_en;
    logic        ref_spinlock_locked;
    logic [1:0]  ref_spinlock_owner;
    logic [31:0] ref_mbox_0to1;
    logic        ref_mbox_0to1_valid;
    logic [31:0] ref_mbox_1to0;
    logic        ref_mbox_1to0_valid;

    // -------------------------------------------------------------------------
    // Milestone & Statistics Counters
    // -------------------------------------------------------------------------
    bit          seen_stage1_pass;
    bit          seen_wdt_rst;
    bit          seen_stage2_pass;
    bit          seen_app_cafe;

    int unsigned crc_checks_passed;
    int unsigned npu_checks_passed;
    int unsigned smp_checks_passed;
    int unsigned spi_checks_passed;
    int unsigned boot_checks_passed;
    int unsigned boot_viol_observed;
    int unsigned wdt_rst_observed;
    int unsigned total_mismatches;
    int unsigned uart_tx_bytes_seen;

    // -------------------------------------------------------------------------
    // Helper: Golden IEEE 802.3 CRC-32 byte step (poly 0xEDB8_8320)
    // -------------------------------------------------------------------------
    static function logic [31:0] crc32_step_byte(
        input logic [31:0] crc_in,
        input logic [7:0]  b_in
    );
        logic [31:0] v;
        v = crc_in ^ {24'd0, b_in};
        for (int i = 0; i < 8; i++) begin
            if (v[0]) v = (v >> 1) ^ 32'hEDB8_8320;
            else      v = (v >> 1);
        end
        return v;
    endfunction

    static function logic [31:0] crc32_step_word_le(
        input logic [31:0] crc_in,
        input logic [31:0] w_in
    );
        logic [31:0] v;
        v = crc32_step_byte(crc_in, w_in[7:0]);
        v = crc32_step_byte(v,      w_in[15:8]);
        v = crc32_step_byte(v,      w_in[23:16]);
        v = crc32_step_byte(v,      w_in[31:24]);
        return v;
    endfunction

    function new(string name = "soc_scoreboard", uvm_component parent = null);
        super.new(name, parent);
        uart_tx_imp = new("uart_tx_imp", this);
        uart_rx_imp = new("uart_rx_imp", this);
        gpio_imp    = new("gpio_imp",    this);
        spi_imp     = new("spi_imp",     this);
        tap_imp     = new("tap_imp",     this);
        boot_imp    = new("boot_imp",    this);
        reset_golden_models();
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("SB", "Failed to get soc_env_cfg from uvm_config_db")
        end
    endfunction

    virtual function void reset_golden_models();
        ref_crc_raw = 32'hFFFF_FFFF;
        for (int i = 0; i < 16; i++) begin
            ref_mat_a[i] = 8'sd0;
            ref_mat_b[i] = 8'sd0;
        end
        for (int r = 0; r < 4; r++) begin
            for (int c = 0; c < 4; c++) begin
                ref_mat_c[r][c] = 20'sd0;
            end
        end
        ref_idx_a           = 4'd0;
        ref_idx_b           = 4'd0;
        ref_idx_r           = 4'd0;
        ref_relu_en         = 1'b0;
        ref_shift           = 4'd0;
        ref_clamp8_en       = 1'b0;

        ref_boot_lock       = 1'b0;
        ref_boot_viol       = 1'b0;
        ref_core1_en        = 1'b0;
        ref_spinlock_locked = 1'b0;
        ref_spinlock_owner  = 2'd0;
        ref_mbox_0to1       = 32'd0;
        ref_mbox_0to1_valid = 1'b0;
        ref_mbox_1to0       = 32'd0;
        ref_mbox_1to0_valid = 1'b0;
    endfunction

    virtual function void clear_milestones();
        seen_stage1_pass = 1'b0;
        seen_wdt_rst     = 1'b0;
        seen_stage2_pass = 1'b0;
        seen_app_cafe    = 1'b0;
    endfunction

    // -------------------------------------------------------------------------
    // UART Analysis Imps
    // -------------------------------------------------------------------------
    virtual function void write_uart_tx(uart_frame_item tr);
        uart_tx_bytes_seen++;
        `uvm_info("SB_UART", $sformatf("DUT TX #%0d: %s", uart_tx_bytes_seen, tr.convert2string()), UVM_MEDIUM)
    endfunction

    virtual function void write_uart_rx(uart_frame_item tr);
        `uvm_info("SB_UART", $sformatf("Host RX: %s", tr.convert2string()), UVM_HIGH)
    endfunction

    // -------------------------------------------------------------------------
    // High-Level Bootloader Transaction Check
    // -------------------------------------------------------------------------
    virtual function void write_boot(boot_tx_item tr);
        if (!cfg.enable_scoreboard) return;

        if (tr.sync_type == BOOT_SYNC_NOISE) begin
            if (tr.boot_lock_after) begin
                total_mismatches++;
                `uvm_error("SB_BOOT", "BOOT_LOCK erroneously engaged on pre-sync noise byte!")
            end
            return;
        end

        case (tr.crc_status)
            BOOT_CRC_PASS: begin
                if (tr.dut_final_resp !== 8'h04) begin
                    total_mismatches++;
                    `uvm_error("SB_BOOT", $sformatf("Expected EOT (0x04) for valid CRC 0x%08x, got 0x%02x",
                               tr.golden_crc, tr.dut_final_resp))
                end else if (tr.ack_count != tr.word_len) begin
                    total_mismatches++;
                    `uvm_error("SB_BOOT", $sformatf("Expected %0d word ACKs, got %0d",
                               tr.word_len, tr.ack_count))
                end else if (!tr.boot_lock_after) begin
                    total_mismatches++;
                    `uvm_error("SB_BOOT", "BOOT_LOCK not engaged after valid EOT boot!")
                end else begin
                    boot_checks_passed++;
                    `uvm_info("SB_BOOT", $sformatf("PASS valid boot: %s", tr.convert2string()), UVM_LOW)
                end
            end
            BOOT_CRC_CORRUPT_1BIT,
            BOOT_CRC_CORRUPT_MULTI: begin
                if (tr.dut_final_resp !== 8'h15) begin
                    total_mismatches++;
                    `uvm_error("SB_BOOT", $sformatf("Expected NAK (0x15) for corrupt CRC (sent=0x%08x gold=0x%08x), got 0x%02x",
                               tr.sent_crc, tr.golden_crc, tr.dut_final_resp))
                end else if (tr.boot_lock_after) begin
                    total_mismatches++;
                    `uvm_error("SB_BOOT", "BOOT_LOCK erroneously engaged on rejected corrupt image!")
                end else begin
                    boot_checks_passed++;
                    `uvm_info("SB_BOOT", $sformatf("PASS corrupt boot rejected with NAK: %s", tr.convert2string()), UVM_LOW)
                end
            end
            BOOT_CRC_TIMEOUT: begin
                if (!tr.boot_lock_after) begin
                    total_mismatches++;
                    `uvm_error("SB_BOOT", "BOOT_LOCK not engaged after bootloader sync timeout!")
                end else begin
                    boot_checks_passed++;
                    `uvm_info("SB_BOOT", $sformatf("PASS timeout boot engaged BOOT_LOCK: %s", tr.convert2string()), UVM_LOW)
                end
            end
            default: ;
        endcase
    endfunction

    // -------------------------------------------------------------------------
    // GPIO Analysis Imp: Instant Fail Signature & Milestone Tracking
    // -------------------------------------------------------------------------
    virtual function void write_gpio(gpio_item tr);
        if (!cfg.enable_scoreboard) return;

        if (tr.gpio_oe === 16'hFFFF) begin
            if ((tr.gpio_out & 16'hFF00) === 16'hDE00) begin
                total_mismatches++;
                `uvm_error("SB_GPIO", $sformatf(
                    "FIRMWARE FAIL SIGNATURE DETECTED! GPIO_OUT=0x%04x (stage=0x%02x) @%0t",
                    tr.gpio_out, tr.gpio_out[7:0], tr.timestamp))
            end else if (!seen_stage1_pass && tr.gpio_out === 16'hA55A) begin
                seen_stage1_pass = 1'b1;
                `uvm_info("SB_GPIO", $sformatf("Stage 1 PASS observed (GPIO_OUT=0xA55A) @%0t", tr.timestamp), UVM_LOW)
            end else if (seen_stage1_pass && seen_wdt_rst && !seen_stage2_pass && tr.gpio_out === 16'hBEEF) begin
                seen_stage2_pass = 1'b1;
                `uvm_info("SB_GPIO", $sformatf("Stage 2 PASS observed (GPIO_OUT=0xBEEF) @%0t", tr.timestamp), UVM_LOW)
            end else if (tr.gpio_out === 16'hCAFE) begin
                seen_app_cafe = 1'b1;
                `uvm_info("SB_GPIO", $sformatf("Bootloader App PASS observed (GPIO_OUT=0xCAFE) @%0t", tr.timestamp), UVM_LOW)
            end
        end
    endfunction

    // -------------------------------------------------------------------------
    // SPI Analysis Imp
    // -------------------------------------------------------------------------
    virtual function void write_spi(spi_item tr);
        if (!cfg.enable_scoreboard) return;

        if (tr.use_loopback) begin
            if (tr.miso_byte !== tr.mosi_byte) begin
                total_mismatches++;
                `uvm_error("SB_SPI", $sformatf("SPI loopback mismatch: %s", tr.convert2string()))
            end else begin
                spi_checks_passed++;
            end
        end else begin
            spi_checks_passed++;
        end
    endfunction

    // -------------------------------------------------------------------------
    // White-Box Tap Analysis Imp: CRC32 + NPU + SMP + Boot-Lock + WDT Models
    // -------------------------------------------------------------------------
    virtual function void write_tap(bus_tap_item tr);
        if (!cfg.enable_scoreboard) return;

        case (tr.evt_type)
            TAP_EVT_HARD_RST: begin
                reset_golden_models();
            end

            TAP_EVT_WDT_RST: begin
                seen_wdt_rst = 1'b1;
                wdt_rst_observed++;
                // Watchdog reset must park Core 1 and clear SMP lock/mailbox valid flags
                if (tr.core1_en !== 1'b0) begin
                    total_mismatches++;
                    `uvm_error("SB_WDT", "WDT reset fired but reg_core1_en != 0!")
                end
                if (tr.spinlock_locked !== 1'b0) begin
                    total_mismatches++;
                    `uvm_error("SB_WDT", "WDT reset fired but spinlock_locked != 0!")
                end
                if (tr.mbox_0to1_valid !== 1'b0 || tr.mbox_1to0_valid !== 1'b0) begin
                    total_mismatches++;
                    `uvm_error("SB_WDT", "WDT reset fired but mailbox valid flags not cleared!")
                end
                ref_core1_en        = 1'b0;
                ref_spinlock_locked = 1'b0;
                ref_mbox_0to1_valid = 1'b0;
                ref_mbox_1to0_valid = 1'b0;
                `uvm_info("SB_WDT", $sformatf("Watchdog reset #%0d verified (Core1 parked, SMP cleared) @%0t",
                          wdt_rst_observed, tr.timestamp), UVM_LOW)
            end

            TAP_EVT_DBUS_XFER: begin
                check_dbus_transfer(tr);
            end

            default: ;
        endcase
    endfunction

    // -------------------------------------------------------------------------
    // Dispatch Data/MMIO Bus Transfers to Golden Models
    // -------------------------------------------------------------------------
    protected virtual function void check_dbus_transfer(bus_tap_item tr);
        logic [23:0] base24;
        base24 = tr.addr[31:8];

        // 1. I-SRAM Boot-Region Write Protection Check
        if (tr.addr[31:12] == 20'h00000 && tr.we && (tr.addr[11:9] == 3'b000)) begin
            if (ref_boot_lock) begin
                if (!tr.boot_prot_hit) begin
                    total_mismatches++;
                    `uvm_error("SB_BOOTLOCK", $sformatf("Write to locked boot addr 0x%08x did not trigger boot_prot_hit!", tr.addr))
                end else begin
                    ref_boot_viol = 1'b1;
                    boot_viol_observed++;
                    smp_checks_passed++;
                    `uvm_info("SB_BOOTLOCK", $sformatf("Verified illegal write to 0x%08x blocked by BOOT_LOCK", tr.addr), UVM_MEDIUM)
                end
            end
        end

        // 2. Mini-NPU Accelerator Model (0x1000_00xx)
        if (base24 == 24'h100000) begin
            model_npu(tr);
        end
        // 3. HW CRC-32 IEEE 802.3 Model (0x2000_03xx)
        else if (base24 == 24'h200003) begin
            model_crc32(tr);
        end
        // 4. SysCtrl / SMP / Security Model (0x2000_05xx)
        else if (base24 == 24'h200005) begin
            model_sysctrl(tr);
        end
    endfunction

    // -------------------------------------------------------------------------
    // Golden HW CRC-32 Reference Model (0x2000_0300)
    // -------------------------------------------------------------------------
    protected virtual function void model_crc32(bus_tap_item tr);
        logic [2:0] reg_sel;
        logic [31:0] exp_val;
        reg_sel = tr.addr[4:2];

        if (tr.we) begin
            case (reg_sel)
                3'd0: if (tr.wdata[0]) ref_crc_raw = 32'hFFFF_FFFF;
                3'd1: ref_crc_raw = crc32_step_byte(ref_crc_raw, tr.wdata[7:0]);
                3'd2: ref_crc_raw = crc32_step_word_le(ref_crc_raw, tr.wdata);
                default: ;
            endcase
        end else begin
            case (reg_sel)
                3'd3: begin // RESULT
                    exp_val = ref_crc_raw ^ 32'hFFFF_FFFF;
                    if (tr.rdata !== exp_val) begin
                        total_mismatches++;
                        `uvm_error("SB_CRC32", $sformatf("CRC32 RESULT mismatch! exp=0x%08x got=0x%08x",
                                   exp_val, tr.rdata))
                    end else begin
                        crc_checks_passed++;
                        `uvm_info("SB_CRC32", $sformatf("CRC32 RESULT match: 0x%08x", tr.rdata), UVM_MEDIUM)
                    end
                end
                3'd4: begin // RAW
                    if (tr.rdata !== ref_crc_raw) begin
                        total_mismatches++;
                        `uvm_error("SB_CRC32", $sformatf("CRC32 RAW mismatch! exp=0x%08x got=0x%08x",
                                   ref_crc_raw, tr.rdata))
                    end else begin
                        crc_checks_passed++;
                    end
                end
                default: ;
            endcase
        end
    endfunction

    // -------------------------------------------------------------------------
    // Golden 4x4 INT8 Mini-NPU + Post-Processing Model (0x1000_0000)
    // -------------------------------------------------------------------------
    protected virtual function void model_npu(bus_tap_item tr);
        logic [3:0]         reg_sel;
        logic [1:0]         r_row, r_col;
        logic signed [19:0] raw_acc, v_relu, v_shift, v_clamp;
        logic [31:0]        exp_word;
        int signed          acc_int;

        reg_sel = tr.addr[5:2];

        if (tr.we) begin
            case (reg_sel)
                4'h0: begin // CTRL
                    if (tr.wdata[0]) begin
                        // Compute exact 4x4 signed INT8 matrix product C = A x B
                        for (int i = 0; i < 4; i++) begin
                            for (int j = 0; j < 4; j++) begin
                                acc_int = 0;
                                for (int k = 0; k < 4; k++) begin
                                    acc_int += int'(ref_mat_a[i*4 + k]) * int'(ref_mat_b[k*4 + j]);
                                end
                                ref_mat_c[i][j] = acc_int[19:0];
                            end
                        end
                    end else if (tr.wdata[1]) begin
                        for (int i = 0; i < 4; i++)
                            for (int j = 0; j < 4; j++)
                                ref_mat_c[i][j] = 20'sd0;
                    end
                end
                4'h2: ref_idx_a = tr.wdata[3:0];
                4'h3: begin
                    ref_mat_a[ref_idx_a] = tr.wdata[7:0];
                    ref_idx_a = ref_idx_a + 4'd1;
                end
                4'h4: ref_idx_b = tr.wdata[3:0];
                4'h5: begin
                    ref_mat_b[ref_idx_b] = tr.wdata[7:0];
                    ref_idx_b = ref_idx_b + 4'd1;
                end
                4'h6: ref_idx_r = tr.wdata[3:0];
                4'h8: begin
                    ref_relu_en   = tr.wdata[0];
                    ref_shift     = tr.wdata[4:1];
                    ref_clamp8_en = tr.wdata[5];
                end
                4'hA: begin // A_PACK
                    ref_mat_a[{ref_idx_a[3:2], 2'd0}] = tr.wdata[7:0];
                    ref_mat_a[{ref_idx_a[3:2], 2'd1}] = tr.wdata[15:8];
                    ref_mat_a[{ref_idx_a[3:2], 2'd2}] = tr.wdata[23:16];
                    ref_mat_a[{ref_idx_a[3:2], 2'd3}] = tr.wdata[31:24];
                    ref_idx_a = ref_idx_a + 4'd4;
                end
                4'hB: begin // B_PACK
                    ref_mat_b[{ref_idx_b[3:2], 2'd0}] = tr.wdata[7:0];
                    ref_mat_b[{ref_idx_b[3:2], 2'd1}] = tr.wdata[15:8];
                    ref_mat_b[{ref_idx_b[3:2], 2'd2}] = tr.wdata[23:16];
                    ref_mat_b[{ref_idx_b[3:2], 2'd3}] = tr.wdata[31:24];
                    ref_idx_b = ref_idx_b + 4'd4;
                end
                default: ;
            endcase
        end else begin
            r_row   = ref_idx_r[1:0];
            r_col   = ref_idx_r[3:2];
            raw_acc = ref_mat_c[r_row][r_col];

            if (reg_sel == 4'h7) begin // R_DATA
                exp_word = {{12{raw_acc[19]}}, raw_acc};
                if (tr.rdata !== exp_word) begin
                    total_mismatches++;
                    `uvm_error("SB_NPU", $sformatf("NPU R_DATA[%0d][%0d] mismatch! exp=%0d (0x%08x) got=%0d (0x%08x)",
                               r_row, r_col, $signed(exp_word), exp_word, $signed(tr.rdata), tr.rdata))
                end else begin
                    npu_checks_passed++;
                end
            end else if (reg_sel == 4'h9) begin // R_POST
                v_relu  = (ref_relu_en && raw_acc[19]) ? 20'sd0 : raw_acc;
                v_shift = v_relu >>> ref_shift;
                if (ref_clamp8_en && (v_shift > 20'sd127))       v_clamp = 20'sd127;
                else if (ref_clamp8_en && (v_shift < -20'sd128)) v_clamp = -20'sd128;
                else                                             v_clamp = v_shift;
                exp_word = {{12{v_clamp[19]}}, v_clamp};

                if (tr.rdata !== exp_word) begin
                    total_mismatches++;
                    `uvm_error("SB_NPU", $sformatf("NPU R_POST[%0d][%0d] mismatch (relu=%0b sh=%0d cl=%0b)! exp=%0d got=%0d",
                               r_row, r_col, ref_relu_en, ref_shift, ref_clamp8_en,
                               $signed(exp_word), $signed(tr.rdata)))
                end else begin
                    npu_checks_passed++;
                end
            end
        end
    endfunction

    // -------------------------------------------------------------------------
    // Golden SysCtrl / Dual-Core SMP Reference Model (0x2000_0500)
    // -------------------------------------------------------------------------
    protected virtual function void model_sysctrl(bus_tap_item tr);
        logic [3:0]  reg_sel;
        logic [31:0] exp_val;
        bit          allow_wr;
        bit          allow_rd_fx;

        reg_sel     = tr.addr[5:2];
        allow_wr    = !tr.wdt_rst && !tr.wdt_expiring;
        allow_rd_fx = !tr.wdt_rst && !tr.wdt_expiring;

        if (!tr.we) begin
            case (reg_sel)
                4'h0: begin // BOOT_LOCK
                    exp_val = {30'd0, ref_boot_viol, ref_boot_lock};
                    if (tr.rdata !== exp_val) begin
                        total_mismatches++;
                        `uvm_error("SB_SMP", $sformatf("BOOT_LOCK mismatch! exp=0x%08x got=0x%08x", exp_val, tr.rdata))
                    end else begin
                        smp_checks_passed++;
                    end
                end
                4'h8: begin // SOC_ID
                    if (tr.rdata !== 32'h564D_3102) begin
                        total_mismatches++;
                        `uvm_error("SB_SMP", $sformatf("SOC_ID mismatch! exp=0x564D3102 got=0x%08x", tr.rdata))
                    end else begin
                        smp_checks_passed++;
                    end
                end
                4'h9: begin // HART_ID
                    exp_val = {30'd0, tr.master_id};
                    if (tr.rdata !== exp_val) begin
                        total_mismatches++;
                        `uvm_error("SB_SMP", $sformatf("HART_ID mismatch for master %0d! exp=0x%08x got=0x%08x",
                                   tr.master_id, exp_val, tr.rdata))
                    end else begin
                        smp_checks_passed++;
                    end
                end
                4'hA: begin // CORE1_CTRL
                    exp_val = {25'd0, ref_mbox_1to0_valid, ref_mbox_0to1_valid,
                               ref_spinlock_owner, ref_spinlock_locked, 1'b0, ref_core1_en};
                    if (tr.rdata !== exp_val) begin
                        total_mismatches++;
                        `uvm_error("SB_SMP", $sformatf("CORE1_CTRL mismatch! exp=0x%08x got=0x%08x", exp_val, tr.rdata))
                    end else begin
                        smp_checks_passed++;
                    end
                end
                4'hC: begin // SPINLOCK atomic test-and-set
                    exp_val = {31'd0, ref_spinlock_locked};
                    if (tr.rdata !== exp_val) begin
                        total_mismatches++;
                        `uvm_error("SB_SMP", $sformatf("SPINLOCK read mismatch (M=%0d)! exp=%0d got=%0d",
                                   tr.master_id, ref_spinlock_locked, tr.rdata[0]))
                    end else begin
                        smp_checks_passed++;
                    end
                    if (allow_rd_fx && !ref_spinlock_locked) begin
                        ref_spinlock_locked = 1'b1;
                        ref_spinlock_owner  = tr.master_id;
                    end
                end
                4'hD: begin // MBOX_0TO1 (auto-ack only by CPU1)
                    if (tr.rdata !== ref_mbox_0to1) begin
                        total_mismatches++;
                        `uvm_error("SB_SMP", $sformatf("MBOX_0TO1 mismatch! exp=0x%08x got=0x%08x", ref_mbox_0to1, tr.rdata))
                    end else begin
                        smp_checks_passed++;
                    end
                    if (allow_rd_fx && (tr.master_id == 2'd1)) begin
                        ref_mbox_0to1_valid = 1'b0;
                    end
                end
                4'hE: begin // MBOX_1TO0 (auto-ack only by CPU0)
                    if (tr.rdata !== ref_mbox_1to0) begin
                        total_mismatches++;
                        `uvm_error("SB_SMP", $sformatf("MBOX_1TO0 mismatch! exp=0x%08x got=0x%08x", ref_mbox_1to0, tr.rdata))
                    end else begin
                        smp_checks_passed++;
                    end
                    if (allow_rd_fx && (tr.master_id == 2'd0)) begin
                        ref_mbox_1to0_valid = 1'b0;
                    end
                end
                default: ;
            endcase
        end else if (allow_wr) begin
            case (reg_sel)
                4'h0: if (tr.wdata[0]) ref_boot_lock = 1'b1;
                4'hA: ref_core1_en = tr.wdata[0];
                4'hC: begin
                    if (!tr.wdata[0]) begin
                        ref_spinlock_locked = 1'b0;
                    end else begin
                        ref_spinlock_locked = 1'b1;
                        ref_spinlock_owner  = tr.master_id;
                    end
                end
                4'hD: begin
                    ref_mbox_0to1       = tr.wdata;
                    ref_mbox_0to1_valid = 1'b1;
                end
                4'hE: begin
                    ref_mbox_1to0       = tr.wdata;
                    ref_mbox_1to0_valid = 1'b1;
                end
                default: ;
            endcase
        end
    endfunction

    virtual function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("SB", "==================================================================", UVM_LOW)
        `uvm_info("SB", "  SOC UVM SCOREBOARD VERIFICATION SUMMARY", UVM_LOW)
        `uvm_info("SB", $sformatf("  CRC-32 Golden Checks : %0d", crc_checks_passed), UVM_LOW)
        `uvm_info("SB", $sformatf("  Mini-NPU Checks      : %0d", npu_checks_passed), UVM_LOW)
        `uvm_info("SB", $sformatf("  SMP/SysCtrl Checks   : %0d", smp_checks_passed), UVM_LOW)
        `uvm_info("SB", $sformatf("  SPI Frame Checks     : %0d", spi_checks_passed), UVM_LOW)
        `uvm_info("SB", $sformatf("  Bootloader Checks    : %0d", boot_checks_passed), UVM_LOW)
        `uvm_info("SB", $sformatf("  Boot-Lock Violations : %0d | WDT Resets : %0d", boot_viol_observed, wdt_rst_observed), UVM_LOW)
        `uvm_info("SB", $sformatf("  Total Mismatches     : %0d", total_mismatches), UVM_LOW)
        `uvm_info("SB", "==================================================================", UVM_LOW)
    endfunction
endclass

`endif
