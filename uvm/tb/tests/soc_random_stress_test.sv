// =============================================================================
// Class       : soc_random_stress_test
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Multi-phase constrained-random coverage-closure stress test
//               for multi-seed regressions:
//                 - Phase 1: Bootloader valid small payload (N=2..4) -> EOT
//                 - Phase 2: Hard reset, noise + corrupt small/med/large CRC -> NAK,
//                            then valid large padded app_update.hex (N>=36) -> EOT + "OK!"
//                 - Phase 3: Hard reset without clearing I-SRAM -> Sync Timeout boot
//                            into stored app at 0x0000_0200 -> BOOT_LOCK + 0xCAFE + "OK!"
//                 - Phase 4: Full Dual-Core self-check (soc_full_test.hex) +
//                            randomized GPIO stimulus sweep for toggle/sync coverage
// =============================================================================
`ifndef SOC_RANDOM_STRESS_TEST_SV
`define SOC_RANDOM_STRESS_TEST_SV

class soc_random_stress_test extends soc_base_test;
    `uvm_component_utils(soc_random_stress_test)

    string boot_hex_path;
    string full_hex_path;

    function new(string name = "soc_random_stress_test", uvm_component parent = null);
        super.new(name, parent);
        boot_hex_path = "../../firmware/bootloader/bootloader.hex";
        full_hex_path = "../../firmware/tests/soc_full_test.hex";
    endfunction

    virtual function void configure_env();
        string plus_boot;
        string plus_full;
        super.configure_env();
        cfg.firmware_hex     = "../../firmware/bootloader/bootloader.hex";
        cfg.app_hex          = "../../firmware/apps/app_update.hex";
        cfg.spi_loopback_en  = 1'b1;
        cfg.check_uart_boot  = 1'b1;
        cfg.expect_wdt_reset = 1'b1;
        cfg.max_poll_cycles  = 90000;
        if ($value$plusargs("BOOT_HEX=%s", plus_boot)) boot_hex_path = plus_boot;
        if ($value$plusargs("FULL_HEX=%s", plus_full)) full_hex_path = plus_full;
    endfunction

    protected virtual task run_boot_phase(
        input string            tag,
        input bit               use_hex,
        input int unsigned      syn_len,
        input int unsigned      pad_nops,
        input int unsigned      noise_cnt,
        input boot_crc_status_e crc_mode
    );
        uart_boot_seq seq;
        seq = uart_boot_seq::type_id::create(tag);
        seq.app_hex_path    = cfg.app_hex;
        seq.use_hex_file    = use_hex;
        seq.synthetic_len   = syn_len;
        seq.pad_nops        = pad_nops;
        seq.num_noise_bytes = noise_cnt;
        seq.crc_mode        = crc_mode;
        seq.mon_h           = env.uart_agt.monitor;
        seq.pin_vif         = cfg.pin_vif;
        seq.tap_vif         = cfg.tap_vif;
        seq.boot_ap         = env.boot_tx_ap;
        seq.start(env.uart_agt.sequencer);
    endtask

    virtual task run_phase(uvm_phase phase);
        gpio_fixed_seq         gpio_fix;
        gpio_random_stress_seq gpio_rnd;
        spi_loopback_seq       spi_lb;
        uart_frame_item        noise_req;
        boot_tx_item           to_summary;
        logic [7:0]            ch0, ch1, ch2;
        bit                    to0, to1, to2;
        int unsigned           cyc;
        int unsigned           rnd_small;
        int unsigned           rnd_med;
        int unsigned           rnd_large;
        int unsigned           rnd_pad;

        phase.raise_objection(this, "soc_random_stress_test active");

        // Randomize length variations within each cg_uart_boot bin
        rnd_small = $urandom_range(2, 4);
        rnd_med   = $urandom_range(6, 20);
        rnd_large = $urandom_range(34, 44);
        rnd_pad   = $urandom_range(8, 16); // 26 + [8..16] = 34..42 (large bin)

        // ---------------------------------------------------------------------
        // Phase 1: Valid Small Payload Boot (N=2..4 -> EOT + BOOT_LOCK)
        // ---------------------------------------------------------------------
        `uvm_info("STRESS_TEST", $sformatf("[Phase 1] Bootloader valid small payload N=%0d", rnd_small), UVM_LOW)
        preload_and_reset(boot_hex_path, 1'b1, 10);
        cfg.pin_vif.wait_cycles(50);

        run_boot_phase("boot_small_ok", 1'b0, rnd_small, 0, $urandom_range(1, 2), BOOT_CRC_PASS);

        // ---------------------------------------------------------------------
        // Phase 2: Corrupt Small/Med/Large + Valid Large Padded app_update.hex
        // ---------------------------------------------------------------------
        `uvm_info("STRESS_TEST", "[Phase 2] Bootloader multi-size corrupt CRC + valid large padded app", UVM_LOW)
        // Hard reset preserves bootloader in I-SRAM and unlocks BOOT_LOCK
        env.sb.clear_milestones();
        env.uart_agt.monitor.flush_dut_tx();
        cfg.pin_vif.apply_reset(10);
        cfg.pin_vif.wait_cycles(50);

        run_boot_phase("boot_small_bad1",  1'b0, rnd_small, 0, 1, BOOT_CRC_CORRUPT_1BIT);
        cfg.pin_vif.wait_cycles(cfg.clks_per_bit * 2);

        run_boot_phase("boot_med_badm",    1'b0, rnd_med,   0, 1, BOOT_CRC_CORRUPT_MULTI);
        cfg.pin_vif.wait_cycles(cfg.clks_per_bit * 2);

        run_boot_phase("boot_large_bad1",  1'b0, rnd_large, 0, 0, BOOT_CRC_CORRUPT_1BIT);
        cfg.pin_vif.wait_cycles(cfg.clks_per_bit * 2);

        run_boot_phase("boot_large_badm",  1'b0, rnd_large, 0, 0, BOOT_CRC_CORRUPT_MULTI);
        cfg.pin_vif.wait_cycles(cfg.clks_per_bit * 2);

        run_boot_phase("boot_large_valid", 1'b1, 0, rnd_pad, 1, BOOT_CRC_PASS);

        env.uart_agt.monitor.wait_dut_tx_byte(ch0, to0, 50000);
        env.uart_agt.monitor.wait_dut_tx_byte(ch1, to1, 50000);
        env.uart_agt.monitor.wait_dut_tx_byte(ch2, to2, 50000);
        if (to0 || to1 || to2 || ch0 !== "O" || ch1 !== "K" || ch2 !== "!") begin
            `uvm_error("STRESS_TEST", "Phase 2 padded app did not transmit \"OK!\"")
        end

        // ---------------------------------------------------------------------
        // Phase 3: Bootloader Sync Timeout -> Auto-Boot stored App at 0x200
        // ---------------------------------------------------------------------
        `uvm_info("STRESS_TEST", "[Phase 3] Bootloader Sync Timeout auto-boot (stored app at 0x0000_0200)", UVM_LOW)
        env.sb.clear_milestones();
        env.uart_agt.monitor.flush_dut_tx();
        cfg.pin_vif.apply_reset(10);
        cfg.pin_vif.wait_cycles(50);

        // Send a single random non-0x7F noise byte then remain silent until timeout
        noise_req = uart_frame_item::type_id::create("timeout_noise");
        noise_req.data           = 8'h3A;
        noise_req.post_stop_clks = 4;
        noise_req.is_noise       = 1'b1;
        cfg.pin_vif.uart_send_byte(noise_req.data, cfg.clks_per_bit, noise_req.post_stop_clks);

        cyc = 0;
        while ((!env.sb.seen_app_cafe || !cfg.tap_vif.boot_lock) && (cyc < cfg.max_poll_cycles)) begin
            @(posedge cfg.pin_vif.clk);
            cyc++;
        end

        to_summary = boot_tx_item::type_id::create("timeout_summary");
        to_summary.sync_type       = BOOT_SYNC_TIMEOUT;
        to_summary.word_len        = 26;
        to_summary.crc_status      = BOOT_CRC_TIMEOUT;
        to_summary.boot_lock_after = cfg.tap_vif.boot_lock;
        env.boot_tx_ap.write(to_summary);

        if (!env.sb.seen_app_cafe || !cfg.tap_vif.boot_lock) begin
            `uvm_error("STRESS_TEST", $sformatf("Phase 3 timeout boot failed after %0d cycles (cafe=%0b lock=%0b)",
                       cyc, env.sb.seen_app_cafe, cfg.tap_vif.boot_lock))
        end else begin
            `uvm_info("STRESS_TEST", $sformatf("[Phase 3] Timeout boot PASS at cycle %0d (GPIO=0xCAFE, BOOT_LOCK=1)", cyc), UVM_LOW)
        end

        // ---------------------------------------------------------------------
        // Phase 4: Full Dual-Core SoC Self-Check + Randomized GPIO Sweep
        // ---------------------------------------------------------------------
        `uvm_info("STRESS_TEST", "[Phase 4] Running full Dual-Core self-check + randomized GPIO stress", UVM_LOW)
        spi_lb = spi_loopback_seq::type_id::create("spi_lb");
        spi_lb.start(env.spi_agt.sequencer);

        gpio_fix = gpio_fixed_seq::type_id::create("gpio_fix");
        gpio_fix.fixed_val   = 16'h1234;
        gpio_fix.hold_cycles = 4;
        gpio_fix.start(env.gpio_agt.sequencer);

        preload_and_reset(full_hex_path, 1'b1, 10);

        cyc = 0;
        while (!env.sb.seen_stage2_pass && (cyc < cfg.max_poll_cycles)) begin
            @(posedge cfg.pin_vif.clk);
            cyc++;
        end

        if (!env.sb.seen_stage2_pass) begin
            `uvm_error("STRESS_TEST", $sformatf("Phase 4 Dual-Core self-check timed out at cycle %0d!", cyc))
        end else begin
            `uvm_info("STRESS_TEST", $sformatf("[Phase 4] Dual-Core self-check PASS in %0d cycles; running GPIO random stress", cyc), UVM_LOW)
            gpio_rnd = gpio_random_stress_seq::type_id::create("gpio_rnd");
            gpio_rnd.num_items = 20;
            gpio_rnd.start(env.gpio_agt.sequencer);
        end

        phase.drop_objection(this, "soc_random_stress_test finished");
    endtask
endclass

`endif
