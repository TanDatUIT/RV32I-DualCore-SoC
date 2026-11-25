// =============================================================================
// Class       : soc_bootloader_test
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Executes firmware/bootloader/bootloader.hex and verifies:
//                 - Phase A: Pre-sync noise bytes + 1-bit corrupt CRC32 -> NAK (0x15)
//                 - Phase B: Small synthetic image + multi-bit corrupt CRC32 -> NAK (0x15)
//                 - Phase C: Valid app_update.hex + golden CRC32 -> EOT (0x04),
//                            BOOT_LOCK=1, GPIO_OUT=0xCAFE, UART TX "OK!"
// =============================================================================
`ifndef SOC_BOOTLOADER_TEST_SV
`define SOC_BOOTLOADER_TEST_SV

class soc_bootloader_test extends soc_base_test;
    `uvm_component_utils(soc_bootloader_test)

    function new(string name = "soc_bootloader_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void configure_env();
        super.configure_env();
        cfg.firmware_hex     = "../../firmware/bootloader/bootloader.hex";
        cfg.app_hex          = "../../firmware/apps/app_update.hex";
        cfg.spi_loopback_en  = 1'b1;
        cfg.check_uart_boot  = 1'b1;
        cfg.expect_wdt_reset = 1'b0;
    endfunction

    virtual task run_phase(uvm_phase phase);
        uart_boot_seq boot_seq_a;
        uart_boot_seq boot_seq_b;
        uart_boot_seq boot_seq_c;
        logic [7:0]   ch0, ch1, ch2;
        bit           to0, to1, to2;

        phase.raise_objection(this, "soc_bootloader_test active");

        // Load Secure UART Bootloader into I-SRAM and release reset
        preload_and_reset(cfg.firmware_hex, 1'b1, 10);
        cfg.pin_vif.wait_cycles(60);

        // ---------------------------------------------------------------------
        // Phase A: Negative Security Test (Noise + 1-bit Corrupted CRC32 -> NAK)
        // ---------------------------------------------------------------------
        `uvm_info("BOOT_TEST", "[Phase A] Testing noise injection + 1-bit corrupted CRC32 -> expect NAK (0x15)", UVM_LOW)
        boot_seq_a = uart_boot_seq::type_id::create("boot_seq_a");
        boot_seq_a.app_hex_path    = cfg.app_hex;
        boot_seq_a.use_hex_file    = 1'b1;
        boot_seq_a.num_noise_bytes = 2;
        boot_seq_a.crc_mode        = BOOT_CRC_CORRUPT_1BIT;
        boot_seq_a.mon_h           = env.uart_agt.monitor;
        boot_seq_a.pin_vif         = cfg.pin_vif;
        boot_seq_a.tap_vif         = cfg.tap_vif;
        boot_seq_a.boot_ap         = env.boot_tx_ap;
        boot_seq_a.start(env.uart_agt.sequencer);

        if (boot_seq_a.final_resp !== 8'h15) begin
            `uvm_error("BOOT_TEST", $sformatf("Phase A expected NAK (0x15), got 0x%02x", boot_seq_a.final_resp))
        end
        if (cfg.pin_vif.o_gpio_out !== 16'h0000) begin
            `uvm_error("BOOT_TEST", $sformatf("Phase A rejected app executed! GPIO_OUT=0x%04x", cfg.pin_vif.o_gpio_out))
        end

        // ---------------------------------------------------------------------
        // Phase B: Negative Security Test (Small Payload + Multi-bit Corrupt -> NAK)
        // ---------------------------------------------------------------------
        cfg.pin_vif.wait_cycles(cfg.clks_per_bit * 2);
        `uvm_info("BOOT_TEST", "[Phase B] Testing small payload (N=3) + multi-bit corrupted CRC32 -> expect NAK (0x15)", UVM_LOW)
        boot_seq_b = uart_boot_seq::type_id::create("boot_seq_b");
        boot_seq_b.use_hex_file    = 1'b0;
        boot_seq_b.synthetic_len   = 3;
        boot_seq_b.num_noise_bytes = 1;
        boot_seq_b.crc_mode        = BOOT_CRC_CORRUPT_MULTI;
        boot_seq_b.mon_h           = env.uart_agt.monitor;
        boot_seq_b.pin_vif         = cfg.pin_vif;
        boot_seq_b.tap_vif         = cfg.tap_vif;
        boot_seq_b.boot_ap         = env.boot_tx_ap;
        boot_seq_b.start(env.uart_agt.sequencer);

        if (boot_seq_b.final_resp !== 8'h15) begin
            `uvm_error("BOOT_TEST", $sformatf("Phase B expected NAK (0x15), got 0x%02x", boot_seq_b.final_resp))
        end

        // ---------------------------------------------------------------------
        // Phase C: Positive Secure Boot (Valid app_update.hex -> EOT + BOOT_LOCK + "OK!")
        // ---------------------------------------------------------------------
        cfg.pin_vif.wait_cycles(cfg.clks_per_bit * 2);
        `uvm_info("BOOT_TEST", "[Phase C] Streaming valid app_update.hex -> expect EOT (0x04), BOOT_LOCK=1, 0xCAFE, \"OK!\"", UVM_LOW)
        boot_seq_c = uart_boot_seq::type_id::create("boot_seq_c");
        boot_seq_c.app_hex_path    = cfg.app_hex;
        boot_seq_c.use_hex_file    = 1'b1;
        boot_seq_c.num_noise_bytes = 0;
        boot_seq_c.crc_mode        = BOOT_CRC_PASS;
        boot_seq_c.mon_h           = env.uart_agt.monitor;
        boot_seq_c.pin_vif         = cfg.pin_vif;
        boot_seq_c.tap_vif         = cfg.tap_vif;
        boot_seq_c.boot_ap         = env.boot_tx_ap;
        boot_seq_c.start(env.uart_agt.sequencer);

        if (boot_seq_c.final_resp !== 8'h04) begin
            `uvm_error("BOOT_TEST", $sformatf("Phase C expected EOT (0x04), got 0x%02x", boot_seq_c.final_resp))
        end

        // Receive "OK!" transmitted by updated user application
        env.uart_agt.monitor.wait_dut_tx_byte(ch0, to0, 50000);
        env.uart_agt.monitor.wait_dut_tx_byte(ch1, to1, 50000);
        env.uart_agt.monitor.wait_dut_tx_byte(ch2, to2, 50000);
        cfg.pin_vif.wait_cycles(20);

        if (to0 || to1 || to2 || ch0 !== "O" || ch1 !== "K" || ch2 !== "!") begin
            `uvm_error("BOOT_TEST", $sformatf("App UART banner mismatch! to=%b%b%b bytes=0x%02x 0x%02x 0x%02x",
                       to0, to1, to2, ch0, ch1, ch2))
        end
        if (cfg.pin_vif.o_gpio_oe !== 16'hFFFF || cfg.pin_vif.o_gpio_out !== 16'hCAFE) begin
            `uvm_error("BOOT_TEST", $sformatf("App GPIO signature mismatch! oe=0x%04x out=0x%04x (expected 0xFFFF / 0xCAFE)",
                       cfg.pin_vif.o_gpio_oe, cfg.pin_vif.o_gpio_out))
        end
        if (cfg.tap_vif.boot_lock !== 1'b1) begin
            `uvm_error("BOOT_TEST", "BOOT_LOCK not engaged after secure boot!")
        end else begin
            `uvm_info("BOOT_TEST", $sformatf("SECURE BOOT VERIFIED! GPIO=0x%04x UART=\"%c%c%c\" BOOT_LOCK=%0b",
                      cfg.pin_vif.o_gpio_out, ch0, ch1, ch2, cfg.tap_vif.boot_lock), UVM_LOW)
        end

        phase.drop_objection(this, "soc_bootloader_test finished");
    endtask
endclass

`endif
