// =============================================================================
// Class       : soc_cov_closure_test
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Directed + interactive UVM coverage closure test executing
//               firmware/tests/soc_cov_closure.hex to close all remaining
//               functional covergroup bins, SVA assertions (11/11), SVA cover
//               directives (4/4), and RTL code coverage across Dual-Core SMP,
//               SRAM RMW, Mini-NPU, DMA, SPI 4-mode/manual-CS, Security/WDT,
//               Timer, CRC32, UART, and GPIO.
// =============================================================================
`ifndef SOC_COV_CLOSURE_TEST_SV
`define SOC_COV_CLOSURE_TEST_SV

class soc_cov_closure_test extends soc_base_test;
    `uvm_component_utils(soc_cov_closure_test)

    function new(string name = "soc_cov_closure_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void configure_env();
        string plus_cov;
        super.configure_env();
        cfg.firmware_hex     = "../../firmware/tests/soc_cov_closure.hex";
        cfg.spi_loopback_en  = 1'b1;
        cfg.check_uart_boot  = 1'b0;
        cfg.expect_wdt_reset = 1'b1;
        cfg.max_poll_cycles  = 150000;
        if ($value$plusargs("COV_HEX=%s", plus_cov)) begin
            cfg.firmware_hex = plus_cov;
        end
    endfunction

    virtual task run_phase(uvm_phase phase);
        gpio_fixed_seq         gpio_fix;
        gpio_random_stress_seq gpio_rnd;
        spi_loopback_seq       spi_lb;
        int unsigned           cyc;
        logic [31:0]           mcycle_val;
        logic [31:0]           minstret0_val;
        logic [31:0]           minstret1_val;
        logic [31:0]           minstret_tot;

        phase.raise_objection(this, "soc_cov_closure_test active");

        // Enable zero-delay SPI loopback for full 40-bin SPI matrix verification
        spi_lb = spi_loopback_seq::type_id::create("spi_lb");
        spi_lb.start(env.spi_agt.sequencer);

        // Drive initial GPIO_IN pattern
        gpio_fix = gpio_fixed_seq::type_id::create("gpio_fix");
        gpio_fix.fixed_val   = 16'h5555;
        gpio_fix.hold_cycles = 4;
        gpio_fix.start(env.gpio_agt.sequencer);

        // Load coverage closure firmware into I-SRAM and release reset
        preload_and_reset(cfg.firmware_hex, 1'b1, 10);

        // Run parallel host stimulus (GPIO_IN toggle sweep + UART RX glitch & frames)
        // alongside firmware execution until Stage 2 PASS (0xBEEF)
        fork
            begin : p_host_stim
                // Wait until UART is enabled by firmware before injecting RX glitch + bytes
                int unsigned w = 0;
                while (!cfg.tap_vif.uart_en && w < 80000) begin
                    @(posedge cfg.pin_vif.clk);
                    w++;
                end
                if (cfg.tap_vif.uart_en) begin
                    // 1. Short RX start-bit glitch (< CLKS_PER_BIT/2 = 8 cycles)
                    //    Covers soc_uart LP_RX_START -> LP_RX_IDLE glitch rejection!
                    cfg.pin_vif.wait_cycles(4);
                    cfg.pin_vif.i_uart_rxd = 1'b0;
                    cfg.pin_vif.wait_cycles(3);
                    cfg.pin_vif.i_uart_rxd = 1'b1;
                    cfg.pin_vif.wait_cycles(12);

                    // 2. Send valid UART RX bytes (0xA5, 0x5A) for RX toggle & drain
                    cfg.pin_vif.uart_send_byte(8'hA5, cfg.clks_per_bit, 8);
                    cfg.pin_vif.uart_send_byte(8'h5A, cfg.clks_per_bit, 8);
                end

                // Sweep GPIO_IN corner & random patterns during execution
                gpio_rnd = gpio_random_stress_seq::type_id::create("gpio_rnd");
                gpio_rnd.num_items = 16;
                gpio_rnd.start(env.gpio_agt.sequencer);
            end

            begin : p_poll_done
                cyc = 0;
                while (!env.sb.seen_stage2_pass && (cyc < cfg.max_poll_cycles)) begin
                    @(posedge cfg.pin_vif.clk);
                    cyc++;
                end
            end
        join

        if (!env.sb.seen_stage1_pass) begin
            `uvm_error("COV_TEST", "Stage 1 PASS (GPIO_OUT=0xA55A) was NOT observed!")
        end
        if (!env.sb.seen_wdt_rst) begin
            `uvm_error("COV_TEST", "Watchdog reset pulse (o_wdt_rst) was NOT observed!")
        end
        if (!env.sb.seen_stage2_pass) begin
            `uvm_error("COV_TEST", $sformatf("TIMEOUT after %0d cycles! stage1=%0b wdt=%0b stage2=%0b gpio_out=0x%04x",
                       cyc, env.sb.seen_stage1_pass, env.sb.seen_wdt_rst, env.sb.seen_stage2_pass,
                       cfg.pin_vif.o_gpio_out))
        end else begin
            cfg.pin_vif.wait_cycles(20);
            mcycle_val    = cfg.tap_vif.dsram_mcycle;
            minstret0_val = cfg.tap_vif.dsram_minstret0;
            minstret1_val = cfg.tap_vif.dsram_minstret1;
            minstret_tot  = minstret0_val + minstret1_val;

            `uvm_info("COV_TEST", "==================================================================", UVM_LOW)
            `uvm_info("COV_TEST", $sformatf("  SOC COVERAGE CLOSURE TEST PASSED IN %0d CYCLES!", cyc), UVM_LOW)
            `uvm_info("COV_TEST", $sformatf("  MCYCLE=%0d | MINSTRET0=%0d | MINSTRET1=%0d | TOTAL=%0d",
                      mcycle_val, minstret0_val, minstret1_val, minstret_tot), UVM_LOW)
            `uvm_info("COV_TEST", "==================================================================", UVM_LOW)
        end

        phase.drop_objection(this, "soc_cov_closure_test finished");
    endtask
endclass

`endif
