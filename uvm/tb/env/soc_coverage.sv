// =============================================================================
// Class       : soc_coverage
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Functional coverage collector implementing all 8 Covergroups
//               from SOC_SPEC_FOR_UVM.md §5.2:
//                 1. cg_uart_boot
//                 2. cg_rv32i_hazards
//                 3. cg_sram_rmw
//                 4. cg_npu_post
//                 5. cg_dma_bus
//                 6. cg_spi_master
//                 7. cg_security_wdt
//                 8. cg_dualcore_smp
// =============================================================================
`ifndef SOC_COVERAGE_SV
`define SOC_COVERAGE_SV

class soc_coverage extends uvm_component;
    `uvm_component_utils(soc_coverage)

    soc_env_cfg cfg;

    uvm_analysis_imp_uart_tx #(uart_frame_item, soc_coverage) uart_tx_imp;
    uvm_analysis_imp_uart_rx #(uart_frame_item, soc_coverage) uart_rx_imp;
    uvm_analysis_imp_gpio    #(gpio_item,       soc_coverage) gpio_imp;
    uvm_analysis_imp_spi     #(spi_item,        soc_coverage) spi_imp;
    uvm_analysis_imp_tap     #(bus_tap_item,    soc_coverage) tap_imp;
    uvm_analysis_imp_boot    #(boot_tx_item,    soc_coverage) boot_imp;

    // -------------------------------------------------------------------------
    // 1. cg_uart_boot
    // -------------------------------------------------------------------------
    covergroup cg_uart_boot with function sample(
        boot_sync_e       sync_t,
        int unsigned      w_len,
        boot_crc_status_e crc_st
    );
        option.per_instance = 1;

        cp_sync_type: coverpoint sync_t {
            bins valid_sync = {BOOT_SYNC_VALID};
            bins noise_byte = {BOOT_SYNC_NOISE};
            bins timeout    = {BOOT_SYNC_TIMEOUT};
        }

        cp_word_len: coverpoint w_len {
            bins small_len = {[1:4]};
            bins med_len   = {[5:32]};
            bins large_len = {[33:255]};
        }

        cp_crc_status: coverpoint crc_st {
            bins pass          = {BOOT_CRC_PASS};
            bins corrupt_1bit  = {BOOT_CRC_CORRUPT_1BIT};
            bins corrupt_multi = {BOOT_CRC_CORRUPT_MULTI};
            bins timeout_crc   = {BOOT_CRC_TIMEOUT};
        }

        cx_len_x_crc: cross cp_word_len, cp_crc_status {
            ignore_bins ignore_timeout = binsof(cp_crc_status.timeout_crc);
        }
    endgroup

    // -------------------------------------------------------------------------
    // 2. cg_rv32i_hazards
    // -------------------------------------------------------------------------
    covergroup cg_rv32i_hazards with function sample(
        logic [6:0] opc,
        logic [2:0] f3,
        logic       f7_5,
        logic [2:0] haz_type,
        logic       is_branch_ex,
        logic [2:0] br_f3,
        logic       br_taken
    );
        option.per_instance = 1;

        cp_opcode_group: coverpoint opc {
            bins alu_r  = {7'b0110011};
            bins alu_i  = {7'b0010011};
            bins load   = {7'b0000011};
            bins store  = {7'b0100011};
            bins branch = {7'b1100011};
            bins jal    = {7'b1101111};
            bins jalr   = {7'b1100111};
            bins lui    = {7'b0110111};
            bins auipc  = {7'b0010111};
        }

        cp_shift_op: coverpoint {f3, f7_5} iff (opc == 7'b0110011 || opc == 7'b0010011) {
            bins sll = {4'b001_0};
            bins srl = {4'b101_0};
            bins sra = {4'b101_1};
        }

        cp_mem_size: coverpoint f3[1:0] iff (opc == 7'b0000011 || opc == 7'b0100011) {
            bins byte_acc = {2'b00};
            bins half_acc = {2'b01};
            bins word_acc = {2'b10};
        }

        cp_branch_type: coverpoint br_f3 iff (is_branch_ex) {
            bins beq  = {3'b000};
            bins bne  = {3'b001};
            bins blt  = {3'b100};
            bins bge  = {3'b101};
            bins bltu = {3'b110};
            bins bgeu = {3'b111};
        }

        cp_branch_taken: coverpoint br_taken iff (is_branch_ex) {
            bins not_taken = {1'b0};
            bins taken     = {1'b1};
        }

        cp_hazard_type: coverpoint haz_type {
            bins none           = {3'd0};
            bins fwd_exmem      = {3'd1};
            bins fwd_memwb      = {3'd2};
            bins wb_to_id       = {3'd3};
            bins load_use_stall = {3'd4};
            bins branch_flush   = {3'd5};
            bins jal_after_mem  = {3'd6};
        }

        cx_opcode_x_hazard: cross cp_opcode_group, cp_hazard_type {
            // LUI / AUIPC / JAL do not read rs1/rs2, so load-use stall is impossible on them
            ignore_bins no_rs_loaduse =
                (binsof(cp_opcode_group.lui) || binsof(cp_opcode_group.auipc) || binsof(cp_opcode_group.jal)) &&
                binsof(cp_hazard_type.load_use_stall);
            ignore_bins jal_after_mem_only_jal =
                (!binsof(cp_opcode_group.jal) && !binsof(cp_opcode_group.jalr)) &&
                binsof(cp_hazard_type.jal_after_mem);
        }
    endgroup

    // -------------------------------------------------------------------------
    // 3. cg_sram_rmw
    // -------------------------------------------------------------------------
    covergroup cg_sram_rmw with function sample(
        bit         bank_dsram,
        logic [2:0] acc_type,
        logic [1:0] contend_mode
    );
        option.per_instance = 1;

        cp_bank: coverpoint bank_dsram {
            bins isram = {1'b0};
            bins dsram = {1'b1};
        }

        cp_access_type: coverpoint acc_type {
            bins read_acc  = {3'd0};
            bins word_wr   = {3'd1};
            bins half_lo   = {3'd2};
            bins half_hi   = {3'd3};
            bins byte_wr0  = {3'd4};
            bins byte_wr1  = {3'd5};
            bins byte_wr2  = {3'd6};
            bins byte_wr3  = {3'd7};
        }

        cp_contention: coverpoint contend_mode {
            bins no_contend      = {2'd0};
            bins isram_if_dbus   = {2'd1};
            bins dsram_par_if    = {2'd2};
        }

        cx_bank_acc_contend: cross cp_bank, cp_access_type, cp_contention {
            ignore_bins isram_no_par   = binsof(cp_bank.isram) && binsof(cp_contention.dsram_par_if);
            ignore_bins dsram_no_ifcon = binsof(cp_bank.dsram) && binsof(cp_contention.isram_if_dbus);
        }
    endgroup

    // -------------------------------------------------------------------------
    // 4. cg_npu_post
    // -------------------------------------------------------------------------
    covergroup cg_npu_post with function sample(
        bit          sample_elem,
        int signed   elem_val,
        bit          load_pack,
        bit          sample_post,
        logic        relu_en,
        logic [3:0]  shift_amt,
        logic        clamp8_en,
        logic [2:0]  acc_sign_bin
    );
        option.per_instance = 1;

        cp_elem_val: coverpoint elem_val iff (sample_elem) {
            bins min_neg = {-128};
            bins neg_mid = {[-127:-1]};
            bins zero    = {0};
            bins pos_mid = {[1:126]};
            bins max_pos = {127};
        }

        cp_load_path: coverpoint load_pack iff (sample_elem) {
            bins reg_data = {1'b0};
            bins dma_pack = {1'b1};
        }

        cp_relu_en: coverpoint relu_en iff (sample_post) {
            bins relu_off = {1'b0};
            bins relu_on  = {1'b1};
        }

        cp_shift: coverpoint shift_amt iff (sample_post) {
            bins sh_zero  = {4'd0};
            bins sh_med   = {[4'd1:4'd4]};
            bins sh_large = {[4'd5:4'd15]};
        }

        cp_clamp8_en: coverpoint clamp8_en iff (sample_post) {
            bins clamp_off = {1'b0};
            bins clamp_on  = {1'b1};
        }

        cp_acc_sign: coverpoint acc_sign_bin iff (sample_post) {
            bins neg_underflow = {3'd0};
            bins neg_inrange   = {3'd1};
            bins zero_acc      = {3'd2};
            bins pos_inrange   = {3'd3};
            bins pos_overflow  = {3'd4};
        }

        cx_post_sign: cross cp_relu_en, cp_clamp8_en, cp_acc_sign;
    endgroup

    // -------------------------------------------------------------------------
    // 5. cg_dma_bus
    // -------------------------------------------------------------------------
    covergroup cg_dma_bus with function sample(
        logic [1:0] inc_mode,
        logic [9:0] len_words,
        bit         cpu_contend
    );
        option.per_instance = 1;

        cp_inc_mode: coverpoint inc_mode {
            bins fixed_fixed = {2'b00};
            bins src_inc     = {2'b01};
            bins dst_inc     = {2'b10};
            bins both_inc    = {2'b11};
        }

        cp_len_bin: coverpoint len_words {
            bins len_0    = {10'd0};
            bins len_1    = {10'd1};
            bins len_4    = {10'd4};
            bins len_mid  = {[10'd2:10'd3], [10'd5:10'd15]};
            bins len_ge16 = {[10'd16:10'd1023]};
        }

        cp_cpu_contention: coverpoint cpu_contend {
            bins no_contend  = {1'b0};
            bins cpu_contend = {1'b1};
        }

        cx_dma_cross: cross cp_inc_mode, cp_len_bin, cp_cpu_contention {
            ignore_bins len0_no_bus = binsof(cp_len_bin.len_0) && binsof(cp_cpu_contention.cpu_contend);
        }
    endgroup

    // -------------------------------------------------------------------------
    // 6. cg_spi_master
    // -------------------------------------------------------------------------
    covergroup cg_spi_master with function sample(
        logic [1:0] mode,
        logic       cs_auto,
        logic [7:0] clkdiv,
        logic [7:0] mosi_data
    );
        option.per_instance = 1;

        cp_mode: coverpoint mode {
            bins mode0 = {2'b00};
            bins mode1 = {2'b01};
            bins mode2 = {2'b10};
            bins mode3 = {2'b11};
        }

        cp_cs_auto: coverpoint cs_auto {
            bins manual_cs = {1'b0};
            bins auto_cs   = {1'b1};
        }

        cp_clkdiv: coverpoint clkdiv {
            bins div_0   = {8'd0};
            bins div_1   = {8'd1};
            bins div_2_3 = {[8'd2:8'd3]};
            bins div_ge4 = {[8'd4:8'd255]};
        }

        cp_data_pattern: coverpoint mosi_data {
            bins pat_00    = {8'h00};
            bins pat_ff    = {8'hFF};
            bins pat_a5    = {8'hA5};
            bins pat_5a    = {8'h5A};
            bins pat_other = {[8'h01:8'h59], [8'h5B:8'hA4], [8'hA6:8'hFE]};
        }

        cx_spi: cross cp_mode, cp_cs_auto, cp_data_pattern;
    endgroup

    // -------------------------------------------------------------------------
    // 7. cg_security_wdt
    // -------------------------------------------------------------------------
    covergroup cg_security_wdt with function sample(
        bit         sample_lock,
        logic       boot_lock_st,
        logic [1:0] wr_region,
        logic       boot_viol_hit,
        bit         sample_wdt,
        logic [1:0] wdt_evt
    );
        option.per_instance = 1;

        cp_boot_lock_state: coverpoint boot_lock_st iff (sample_lock) {
            bins unlocked = {1'b0};
            bins locked   = {1'b1};
        }

        cp_write_region: coverpoint wr_region iff (sample_lock) {
            bins boot_region = {2'd0}; // 0x000..0x1FF
            bins app_region  = {2'd1}; // 0x200..0xFFF
            bins other_mem   = {2'd2}; // D-SRAM / MMIO
        }

        cp_boot_viol: coverpoint boot_viol_hit iff (sample_lock) {
            bins no_viol  = {1'b0};
            bins viol_hit = {1'b1};
        }

        cp_wdt_event: coverpoint wdt_evt iff (sample_wdt) {
            bins kick_ok      = {2'd0};
            bins kick_bad_key = {2'd1};
            bins expired_rst  = {2'd2};
            bins expired_w1c  = {2'd3};
        }

        cx_lock_region: cross cp_boot_lock_state, cp_write_region;
    endgroup

    // -------------------------------------------------------------------------
    // 8. cg_dualcore_smp
    // -------------------------------------------------------------------------
    covergroup cg_dualcore_smp with function sample(
        bit         sample_hart,
        logic [1:0] hart_master,
        bit         sample_c1ctrl,
        logic [1:0] c1_evt,
        bit         sample_spin,
        logic [1:0] spin_op,
        bit         sample_mbox,
        logic [2:0] mbox_op,
        bit         sample_rr,
        logic [1:0] rr_master,
        logic [1:0] rr_win,
        logic       spin_state,
        bit         sample_ifetch,
        bit         dual_ifetch,
        bit         dbus_3way
    );
        option.per_instance = 1;

        cp_hart_id_rd: coverpoint hart_master iff (sample_hart) {
            bins cpu0 = {2'd0};
            bins cpu1 = {2'd1};
            bins dma  = {2'd2};
        }

        cp_core1_ctrl: coverpoint c1_evt iff (sample_c1ctrl) {
            bins c1_disabled  = {2'd0};
            bins c1_enabled   = {2'd1};
            bins c1_rst_pulse = {2'd2};
            bins c1_boot_pc   = {2'd3};
        }

        cp_spinlock_op: coverpoint spin_op iff (sample_spin) {
            bins acq_ok   = {2'd0};
            bins acq_busy = {2'd1};
            bins release_op = {2'd2};
        }

        cp_mbox_op: coverpoint mbox_op iff (sample_mbox) {
            bins mbox01_wr          = {3'd0};
            bins mbox01_rd_c1_clr   = {3'd1};
            bins mbox01_rd_noclr    = {3'd2};
            bins mbox10_wr          = {3'd3};
            bins mbox10_rd_c0_clr   = {3'd4};
            bins mbox10_rd_noclr    = {3'd5};
        }

        cp_master_id: coverpoint rr_master iff (sample_rr) {
            bins m_cpu0 = {2'd0};
            bins m_cpu1 = {2'd1};
            bins m_dma  = {2'd2};
        }

        cp_rr_winner: coverpoint rr_win iff (sample_rr) {
            bins win_cpu0 = {2'd0};
            bins win_cpu1 = {2'd1};
            bins win_dma  = {2'd2};
        }

        cp_spinlock_state: coverpoint spin_state iff (sample_rr) {
            bins unlocked = {1'b0};
            bins locked   = {1'b1};
        }

        cp_ifetch_contend: coverpoint dual_ifetch iff (sample_ifetch) {
            bins single_core     = {1'b0};
            bins dual_core_fetch = {1'b1};
        }

        cp_dbus_3way: coverpoint dbus_3way iff (sample_rr) {
            bins not_3way   = {1'b0};
            bins all3_req   = {1'b1};
        }

        cx_smp: cross cp_master_id, cp_rr_winner, cp_spinlock_state {
            // Only the granted master is recorded as rr_master on a grant event
            ignore_bins diag_only =
                (binsof(cp_master_id.m_cpu0) && !binsof(cp_rr_winner.win_cpu0)) ||
                (binsof(cp_master_id.m_cpu1) && !binsof(cp_rr_winner.win_cpu1)) ||
                (binsof(cp_master_id.m_dma)  && !binsof(cp_rr_winner.win_dma));
        }
    endgroup

    // -------------------------------------------------------------------------
    // Constructor & Build
    // -------------------------------------------------------------------------
    function new(string name = "soc_coverage", uvm_component parent = null);
        super.new(name, parent);
        uart_tx_imp = new("uart_tx_imp", this);
        uart_rx_imp = new("uart_rx_imp", this);
        gpio_imp    = new("gpio_imp",    this);
        spi_imp     = new("spi_imp",     this);
        tap_imp     = new("tap_imp",     this);
        boot_imp    = new("boot_imp",    this);

        // Construct all 8 covergroups inside new()
        cg_uart_boot    = new();
        cg_rv32i_hazards = new();
        cg_sram_rmw     = new();
        cg_npu_post     = new();
        cg_dma_bus      = new();
        cg_spi_master   = new();
        cg_security_wdt = new();
        cg_dualcore_smp = new();
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("COV", "Failed to get soc_env_cfg from uvm_config_db")
        end
    endfunction

    // -------------------------------------------------------------------------
    // Subscribers
    // -------------------------------------------------------------------------
    virtual function void write_uart_tx(uart_frame_item tr);
        // Tracked via boot_tx_item for protocol coverage
    endfunction

    virtual function void write_uart_rx(uart_frame_item tr);
        if (!cfg.enable_coverage) return;
        if (tr.is_noise) begin
            cg_uart_boot.sample(BOOT_SYNC_NOISE, 1, BOOT_CRC_TIMEOUT);
        end
    endfunction

    virtual function void write_boot(boot_tx_item tr);
        if (!cfg.enable_coverage) return;
        cg_uart_boot.sample(tr.sync_type, tr.word_len, tr.crc_status);
    endfunction

    virtual function void write_gpio(gpio_item tr);
        // GPIO coverage tracked through system-level checks
    endfunction

    virtual function void write_spi(spi_item tr);
        if (!cfg.enable_coverage) return;
        cg_spi_master.sample({tr.cpol, tr.cpha}, tr.cs_auto, tr.clkdiv, tr.mosi_byte);
    endfunction

    virtual function void write_tap(bus_tap_item tr);
        if (!cfg.enable_coverage) return;

        case (tr.evt_type)
            TAP_EVT_CPU_PIPE:   sample_cpu_pipe(tr);
            TAP_EVT_DBUS_GRANT: sample_dbus_grant(tr);
            TAP_EVT_DBUS_XFER:  sample_dbus_xfer(tr);
            TAP_EVT_IFETCH:     sample_ifetch(tr);
            TAP_EVT_WDT_RST:    cg_security_wdt.sample(1'b0, 1'b0, 2'd0, 1'b0, 1'b1, 2'd2);
            default: ;
        endcase
    endfunction

    // -------------------------------------------------------------------------
    // Helper Samplers
    // -------------------------------------------------------------------------
    protected virtual function void sample_cpu_pipe(bus_tap_item tr);
        logic [2:0] haz_type;
        if (tr.load_use) begin
            haz_type = 3'd4;
        end else if (tr.idex_jump && tr.exmem_memop) begin
            haz_type = 3'd6;
        end else if (tr.br_taken) begin
            haz_type = 3'd5;
        end else if (tr.fwd_exmem) begin
            haz_type = 3'd1;
        end else if (tr.fwd_memwb) begin
            haz_type = 3'd2;
        end else if (tr.wb_id_bypass) begin
            haz_type = 3'd3;
        end else begin
            haz_type = 3'd0;
        end

        cg_rv32i_hazards.sample(
            tr.opcode, tr.funct3, tr.funct7_5,
            haz_type,
            tr.idex_branch, tr.idex_funct3, tr.br_taken
        );
    endfunction

    protected virtual function void sample_dbus_grant(bus_tap_item tr);
        bit is_3way;
        is_3way = (tr.dmem0_req && tr.dmem1_req && tr.dma_req);
        cg_dualcore_smp.sample(
            1'b0, 2'd0,
            1'b0, 2'd0,
            1'b0, 2'd0,
            1'b0, 3'd0,
            1'b1, tr.master_id, tr.rr_winner, tr.spinlock_locked,
            1'b0, 1'b0,
            is_3way
        );
    endfunction

    protected virtual function void sample_ifetch(bus_tap_item tr);
        bit dual_if;
        dual_if = (tr.imem0_req && tr.imem1_req);
        cg_dualcore_smp.sample(
            1'b0, 2'd0,
            1'b0, 2'd0,
            1'b0, 2'd0,
            1'b0, 3'd0,
            1'b0, 2'd0, 2'd0, 1'b0,
            1'b1, dual_if,
            1'b0
        );
    endfunction

    protected virtual function void sample_dbus_xfer(bus_tap_item tr);
        logic [2:0] acc_type;
        logic [1:0] contend_mode;
        logic [1:0] wr_region;
        logic [2:0] sign_bin;
        logic [3:0] reg_sel4;
        logic [2:0] reg_sel3;

        // 1. SRAM RMW coverage (I-SRAM 0x0000_0xxx & D-SRAM 0x0000_1xxx)
        if (tr.addr[31:12] == 20'h00000 || tr.addr[31:12] == 20'h00001) begin
            bit is_dsram;
            is_dsram = (tr.addr[31:12] == 20'h00001);

            if (!tr.we)                   acc_type = 3'd0;
            else if (tr.be == 4'b1111)    acc_type = 3'd1;
            else if (tr.be == 4'b0011)    acc_type = 3'd2;
            else if (tr.be == 4'b1100)    acc_type = 3'd3;
            else if (tr.be == 4'b0001)    acc_type = 3'd4;
            else if (tr.be == 4'b0010)    acc_type = 3'd5;
            else if (tr.be == 4'b0100)    acc_type = 3'd6;
            else                          acc_type = 3'd7;

            if (!is_dsram && (tr.imem0_req || tr.imem1_req))
                contend_mode = 2'd1;
            else if (is_dsram && (tr.isram_state == 2'd1 || tr.isram_state == 2'd2))
                contend_mode = 2'd2;
            else
                contend_mode = 2'd0;

            cg_sram_rmw.sample(is_dsram, acc_type, contend_mode);
        end

        // 2. Security / Boot-Lock write region coverage
        if (tr.we) begin
            if (tr.addr[31:12] == 20'h00000 && tr.addr[11:9] == 3'b000)
                wr_region = 2'd0;
            else if (tr.addr[31:12] == 20'h00000)
                wr_region = 2'd1;
            else
                wr_region = 2'd2;

            cg_security_wdt.sample(1'b1, tr.boot_lock, wr_region, tr.boot_prot_hit, 1'b0, 2'd0);
        end

        // 3. Mini-NPU coverage (0x1000_00xx)
        if (tr.addr[31:8] == 24'h100000) begin
            reg_sel4 = tr.addr[5:2];
            if (tr.we && (reg_sel4 == 4'h3 || reg_sel4 == 4'h5)) begin
                // A_DATA / B_DATA single element load
                cg_npu_post.sample(1'b1, int'($signed(tr.wdata[7:0])), 1'b0, 1'b0, 1'b0, 4'd0, 1'b0, 3'd0);
            end else if (tr.we && (reg_sel4 == 4'hA || reg_sel4 == 4'hB)) begin
                // A_PACK / B_PACK 4-byte DMA-friendly load
                cg_npu_post.sample(1'b1, int'($signed(tr.wdata[7:0])),   1'b1, 1'b0, 1'b0, 4'd0, 1'b0, 3'd0);
                cg_npu_post.sample(1'b1, int'($signed(tr.wdata[15:8])),  1'b1, 1'b0, 1'b0, 4'd0, 1'b0, 3'd0);
                cg_npu_post.sample(1'b1, int'($signed(tr.wdata[23:16])), 1'b1, 1'b0, 1'b0, 4'd0, 1'b0, 3'd0);
                cg_npu_post.sample(1'b1, int'($signed(tr.wdata[31:24])), 1'b1, 1'b0, 1'b0, 4'd0, 1'b0, 3'd0);
            end else if (!tr.we && (reg_sel4 == 4'h7 || reg_sel4 == 4'h9)) begin
                // R_DATA / R_POST read
                if (tr.accel_res_col < -20'sd128)      sign_bin = 3'd0;
                else if (tr.accel_res_col < 20'sd0)    sign_bin = 3'd1;
                else if (tr.accel_res_col == 20'sd0)   sign_bin = 3'd2;
                else if (tr.accel_res_col <= 20'sd127) sign_bin = 3'd3;
                else                                   sign_bin = 3'd4;

                cg_npu_post.sample(
                    1'b0, 0, 1'b0,
                    1'b1, tr.accel_relu_en, tr.accel_shift, tr.accel_clamp8_en, sign_bin
                );
            end
        end

        // 4. DMA coverage (0x1000_01xx CTRL start & DMA master transfers)
        if (tr.addr[31:8] == 24'h100001 && tr.we) begin
            reg_sel3 = tr.addr[4:2];
            if (reg_sel3 == 3'd0 && tr.wdata[0]) begin
                cg_dma_bus.sample({tr.wdata[2], tr.wdata[1]}, tr.dma_len_words, 1'b0);
            end
        end
        if (tr.master_id == 2'd2) begin
            cg_dma_bus.sample({tr.dma_dst_inc, tr.dma_src_inc}, tr.dma_len_words,
                              (tr.dmem0_req || tr.dmem1_req));
        end

        // 5. SysCtrl / WDT / Dual-Core SMP coverage (0x2000_05xx)
        if (tr.addr[31:8] == 24'h200005) begin
            reg_sel4 = tr.addr[5:2];
            // WDT events
            if (tr.we && reg_sel4 == 4'h3) begin // WDT_KICK
                cg_security_wdt.sample(1'b0, 1'b0, 2'd0, 1'b0, 1'b1,
                                       (tr.wdata == 32'h5A5A_A5A5) ? 2'd0 : 2'd1);
            end else if (tr.we && reg_sel4 == 4'h1 && tr.wdata[1]) begin // WDT_CTRL W1C expired
                cg_security_wdt.sample(1'b0, 1'b0, 2'd0, 1'b0, 1'b1, 2'd3);
            end

            // HART_ID read
            if (!tr.we && reg_sel4 == 4'h9) begin
                cg_dualcore_smp.sample(1'b1, tr.master_id, 1'b0, 2'd0, 1'b0, 2'd0, 1'b0, 3'd0,
                                       1'b0, 2'd0, 2'd0, 1'b0, 1'b0, 1'b0, 1'b0);
            end
            // CORE1_CTRL / CORE1_BOOT_PC write
            if (tr.we && reg_sel4 == 4'hA) begin
                cg_dualcore_smp.sample(1'b0, 2'd0, 1'b1, tr.wdata[0] ? 2'd1 : 2'd0,
                                       1'b0, 2'd0, 1'b0, 3'd0, 1'b0, 2'd0, 2'd0, 1'b0, 1'b0, 1'b0, 1'b0);
                if (tr.wdata[1]) begin
                    cg_dualcore_smp.sample(1'b0, 2'd0, 1'b1, 2'd2,
                                           1'b0, 2'd0, 1'b0, 3'd0, 1'b0, 2'd0, 2'd0, 1'b0, 1'b0, 1'b0, 1'b0);
                end
            end else if (tr.we && reg_sel4 == 4'hB) begin
                cg_dualcore_smp.sample(1'b0, 2'd0, 1'b1, 2'd3,
                                       1'b0, 2'd0, 1'b0, 3'd0, 1'b0, 2'd0, 2'd0, 1'b0, 1'b0, 1'b0, 1'b0);
            end
            // SPINLOCK
            if (reg_sel4 == 4'hC) begin
                logic [1:0] sp_op;
                if (!tr.we) sp_op = tr.rdata[0] ? 2'd1 : 2'd0;
                else        sp_op = 2'd2;
                cg_dualcore_smp.sample(1'b0, 2'd0, 1'b0, 2'd0, 1'b1, sp_op,
                                       1'b0, 3'd0, 1'b0, 2'd0, 2'd0, 1'b0, 1'b0, 1'b0, 1'b0);
            end
            // MBOX_0TO1 / MBOX_1TO0
            if (reg_sel4 == 4'hD) begin
                logic [2:0] mb_op;
                if (tr.we)                     mb_op = 3'd0;
                else if (tr.master_id == 2'd1) mb_op = 3'd1;
                else                           mb_op = 3'd2;
                cg_dualcore_smp.sample(1'b0, 2'd0, 1'b0, 2'd0, 1'b0, 2'd0, 1'b1, mb_op,
                                       1'b0, 2'd0, 2'd0, 1'b0, 1'b0, 1'b0, 1'b0);
            end else if (reg_sel4 == 4'hE) begin
                logic [2:0] mb_op;
                if (tr.we)                     mb_op = 3'd3;
                else if (tr.master_id == 2'd0) mb_op = 3'd4;
                else                           mb_op = 3'd5;
                cg_dualcore_smp.sample(1'b0, 2'd0, 1'b0, 2'd0, 1'b0, 2'd0, 1'b1, mb_op,
                                       1'b0, 2'd0, 2'd0, 1'b0, 1'b0, 1'b0, 1'b0);
            end
        end
    endfunction

    virtual function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("COV", "==================================================================", UVM_LOW)
        `uvm_info("COV", "  SOC FUNCTIONAL COVERAGE SUMMARY (8 COVERGROUPS)", UVM_LOW)
        `uvm_info("COV", $sformatf("  1. cg_uart_boot     : %6.2f %%", cg_uart_boot.get_inst_coverage()),     UVM_LOW)
        `uvm_info("COV", $sformatf("  2. cg_rv32i_hazards : %6.2f %%", cg_rv32i_hazards.get_inst_coverage()), UVM_LOW)
        `uvm_info("COV", $sformatf("  3. cg_sram_rmw      : %6.2f %%", cg_sram_rmw.get_inst_coverage()),      UVM_LOW)
        `uvm_info("COV", $sformatf("  4. cg_npu_post      : %6.2f %%", cg_npu_post.get_inst_coverage()),      UVM_LOW)
        `uvm_info("COV", $sformatf("  5. cg_dma_bus       : %6.2f %%", cg_dma_bus.get_inst_coverage()),       UVM_LOW)
        `uvm_info("COV", $sformatf("  6. cg_spi_master    : %6.2f %%", cg_spi_master.get_inst_coverage()),    UVM_LOW)
        `uvm_info("COV", $sformatf("  7. cg_security_wdt  : %6.2f %%", cg_security_wdt.get_inst_coverage()),  UVM_LOW)
        `uvm_info("COV", $sformatf("  8. cg_dualcore_smp  : %6.2f %%", cg_dualcore_smp.get_inst_coverage()),  UVM_LOW)
        `uvm_info("COV", "==================================================================", UVM_LOW)
    endfunction
endclass

`endif
