// =============================================================================
// Class       : soc_base_test
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Base UVM test configuring soc_env_cfg, explicit-unit timeout,
//               firmware plusargs, backdoor I-SRAM preload helper, and final
//               PASS/FAIL summary.
// =============================================================================
`ifndef SOC_BASE_TEST_SV
`define SOC_BASE_TEST_SV

class soc_base_test extends uvm_test;
    `uvm_component_utils(soc_base_test)

    soc_env_cfg cfg;
    soc_env     env;

    function new(string name = "soc_base_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // Override in derived tests to customize default firmware & mode knobs
    virtual function void configure_env();
        cfg.clks_per_bit      = 16;
        cfg.spi_loopback_en   = 1'b1;
        cfg.uart_is_active    = UVM_ACTIVE;
        cfg.gpio_is_active    = UVM_ACTIVE;
        cfg.spi_is_active     = UVM_ACTIVE;
        cfg.enable_scoreboard = 1'b1;
        cfg.enable_coverage   = 1'b1;
    endfunction

    virtual function void build_phase(uvm_phase phase);
        string plus_fw;
        string plus_app;

        super.build_phase(phase);

        cfg = soc_env_cfg::type_id::create("cfg");
        configure_env();

        // Allow command-line override via +FW_HEX= and +APP_HEX=
        if ($value$plusargs("FW_HEX=%s", plus_fw)) begin
            cfg.firmware_hex = plus_fw;
        end
        if ($value$plusargs("APP_HEX=%s", plus_app)) begin
            cfg.app_hex = plus_app;
        end

        if (!uvm_config_db#(virtual soc_pin_if)::get(this, "", "pin_vif", cfg.pin_vif)) begin
            `uvm_fatal("BASE_TEST", "Failed to get virtual soc_pin_if (pin_vif) from uvm_config_db")
        end
        if (!uvm_config_db#(virtual soc_tap_if)::get(this, "", "tap_vif", cfg.tap_vif)) begin
            `uvm_fatal("BASE_TEST", "Failed to get virtual soc_tap_if (tap_vif) from uvm_config_db")
        end

        uvm_config_db#(soc_env_cfg)::set(this, "*", "soc_env_cfg", cfg);
        env = soc_env::type_id::create("env", this);
    endfunction

    virtual function void start_of_simulation_phase(uvm_phase phase);
        super.start_of_simulation_phase(phase);
        // QuestaSim built-in uvm-1.1d uvm_pkg uses 1ps timeunit while soc_uvm_pkg uses 1ns/1ps;
        // 64'd50_000_000_000 in uvm_pkg 1ps units = 50ms simulation timeout.
        uvm_top.set_timeout(64'd50_000_000_000, 1);
    endfunction

    // Helper: assert reset, backdoor-load I-SRAM via tb_soc_uvm_top, release reset
    virtual task preload_and_reset(
        input string       hex_path,
        input bit          clear_sram = 1'b1,
        input int unsigned hold_clks  = 10
    );
        `uvm_info("BASE_TEST", $sformatf("Preloading I-SRAM from '%s' (clear_sram=%0b)", hex_path, clear_sram), UVM_LOW)
        cfg.pin_vif.resetn     = 1'b0;
        cfg.pin_vif.i_uart_rxd = 1'b1;
        cfg.pin_vif.wait_cycles(2);

        cfg.pin_vif.request_isram_load(hex_path, clear_sram);
        env.sb.clear_milestones();
        env.uart_agt.monitor.flush_dut_tx();

        cfg.pin_vif.apply_reset(hold_clks);
    endtask

    virtual function void report_phase(uvm_phase phase);
        uvm_report_server srv;
        int unsigned err_cnt;
        int unsigned fatal_cnt;

        super.report_phase(phase);
        srv       = uvm_report_server::get_server();
        err_cnt   = srv.get_severity_count(UVM_ERROR);
        fatal_cnt = srv.get_severity_count(UVM_FATAL);

        `uvm_info("BASE_TEST", "==================================================================", UVM_LOW)
        if (err_cnt == 0 && fatal_cnt == 0) begin
            `uvm_info("BASE_TEST", $sformatf("  [UVM TEST PASSED] %s (0 errors, 0 fatals)", get_type_name()), UVM_LOW)
        end else begin
            `uvm_info("BASE_TEST", $sformatf("  [UVM TEST FAILED] %s (%0d errors, %0d fatals)",
                      get_type_name(), err_cnt, fatal_cnt), UVM_LOW)
        end
        `uvm_info("BASE_TEST", "==================================================================", UVM_LOW)
    endfunction
endclass

`endif
