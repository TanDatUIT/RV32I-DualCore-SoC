// =============================================================================
// Class       : soc_full_selfcheck_test
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Executes firmware/tests/soc_full_test.hex (including Dual-Core
//               TEST 5B SMP), verifies Stage 1 (0xA55A) -> WDT pulse -> Stage 2
//               (0xBEEF), validates UART TX smoke ('T'), and logs MCYCLE,
//               MINSTRET0, MINSTRET1, and Dual-Core CPI from D-SRAM.
// =============================================================================
`ifndef SOC_FULL_SELFCHECK_TEST_SV
`define SOC_FULL_SELFCHECK_TEST_SV

class soc_full_selfcheck_test extends soc_base_test;
    `uvm_component_utils(soc_full_selfcheck_test)

    function new(string name = "soc_full_selfcheck_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void configure_env();
        super.configure_env();
        cfg.firmware_hex     = "../../firmware/tests/soc_full_test.hex";
        cfg.spi_loopback_en  = 1'b1;
        cfg.check_uart_boot  = 1'b0;
        cfg.expect_wdt_reset = 1'b1;
        cfg.max_poll_cycles  = 60000;
    endfunction

    virtual task run_phase(uvm_phase phase);
        gpio_fixed_seq   gpio_seq;
        spi_loopback_seq spi_seq;
        int unsigned     cyc;
        logic [31:0]     mcycle_val;
        logic [31:0]     minstret0_val;
        logic [31:0]     minstret1_val;
        logic [31:0]     minstret_tot;
        logic [31:0]     cpi_x100;

        phase.raise_objection(this, "soc_full_selfcheck_test active");

        // Configure SPI zero-delay loopback and drive GPIO_IN = 16'h1234
        spi_seq = spi_loopback_seq::type_id::create("spi_seq");
        spi_seq.start(env.spi_agt.sequencer);

        gpio_seq = gpio_fixed_seq::type_id::create("gpio_seq");
        gpio_seq.fixed_val   = 16'h1234;
        gpio_seq.hold_cycles = 4;
        gpio_seq.start(env.gpio_agt.sequencer);

        // Load full SoC self-check firmware and release reset
        preload_and_reset(cfg.firmware_hex, 1'b1, 10);

        // Poll for Stage 1 (0xA55A) -> WDT Reset -> Stage 2 (0xBEEF)
        cyc = 0;
        while (!env.sb.seen_stage2_pass && (cyc < cfg.max_poll_cycles)) begin
            @(posedge cfg.pin_vif.clk);
            cyc++;
        end

        if (!env.sb.seen_stage1_pass) begin
            `uvm_error("FULL_TEST", "Stage 1 PASS (GPIO_OUT=0xA55A) was NOT observed!")
        end
        if (!env.sb.seen_wdt_rst) begin
            `uvm_error("FULL_TEST", "Watchdog reset pulse (o_wdt_rst) was NOT observed!")
        end
        if (!env.sb.seen_stage2_pass) begin
            `uvm_error("FULL_TEST", $sformatf("TIMEOUT after %0d cycles! stage1=%0b wdt=%0b stage2=%0b gpio_out=0x%04x",
                       cyc, env.sb.seen_stage1_pass, env.sb.seen_wdt_rst, env.sb.seen_stage2_pass,
                       cfg.pin_vif.o_gpio_out))
        end else begin
            // Allow D-SRAM backdoor mirrors to settle
            cfg.pin_vif.wait_cycles(20);

            mcycle_val    = cfg.tap_vif.dsram_mcycle;
            minstret0_val = cfg.tap_vif.dsram_minstret0;
            minstret1_val = cfg.tap_vif.dsram_minstret1;
            minstret_tot  = minstret0_val + minstret1_val;
            cpi_x100      = (minstret_tot != 32'd0) ? ((mcycle_val * 32'd100) / minstret_tot) : 32'd0;

            if (minstret0_val == 32'd0 || minstret1_val == 32'd0) begin
                `uvm_error("FULL_TEST", $sformatf("Expected non-zero Dual-Core retirement counts: MINSTRET0=%0d MINSTRET1=%0d",
                           minstret0_val, minstret1_val))
            end

            `uvm_info("FULL_TEST", "==================================================================", UVM_LOW)
            `uvm_info("FULL_TEST", $sformatf("  DUAL-CORE SELF-CHECK COMPLETED IN %0d CYCLES!", cyc), UVM_LOW)
            `uvm_info("FULL_TEST", $sformatf("  MCYCLE=%0d | MINSTRET0=%0d | MINSTRET1=%0d | TOTAL=%0d | Dual-Core CPI x100=%0d",
                      mcycle_val, minstret0_val, minstret1_val, minstret_tot, cpi_x100), UVM_LOW)
            `uvm_info("FULL_TEST", "==================================================================", UVM_LOW)
        end

        phase.drop_objection(this, "soc_full_selfcheck_test finished");
    endtask
endclass

`endif
