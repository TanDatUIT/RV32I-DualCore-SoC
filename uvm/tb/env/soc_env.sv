// =============================================================================
// Class       : soc_env
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Top-level UVM environment connecting uart_agent, gpio_agent,
//               spi_agent, sys_tap_agent, soc_scoreboard, and soc_coverage.
// =============================================================================
`ifndef SOC_ENV_SV
`define SOC_ENV_SV

class soc_env extends uvm_env;
    `uvm_component_utils(soc_env)

    soc_env_cfg    cfg;

    uart_agent     uart_agt;
    gpio_agent     gpio_agt;
    spi_agent      spi_agt;
    sys_tap_agent  tap_agt;

    soc_scoreboard sb;
    soc_coverage   cov;

    // Analysis port for test/sequence-level bootloader transaction summaries
    uvm_analysis_port #(boot_tx_item) boot_tx_ap;

    function new(string name = "soc_env", uvm_component parent = null);
        super.new(name, parent);
        boot_tx_ap = new("boot_tx_ap", this);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("ENV", "Failed to get soc_env_cfg from uvm_config_db")
        end

        uart_agt = uart_agent::type_id::create("uart_agt", this);
        gpio_agt = gpio_agent::type_id::create("gpio_agt", this);
        spi_agt  = spi_agent::type_id::create("spi_agt", this);
        tap_agt  = sys_tap_agent::type_id::create("tap_agt", this);

        sb       = soc_scoreboard::type_id::create("sb", this);
        cov      = soc_coverage::type_id::create("cov", this);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);

        // Connect monitors -> scoreboard
        uart_agt.tx_ap.connect(sb.uart_tx_imp);
        uart_agt.rx_ap.connect(sb.uart_rx_imp);
        gpio_agt.ap.connect(sb.gpio_imp);
        spi_agt.ap.connect(sb.spi_imp);
        tap_agt.ap.connect(sb.tap_imp);
        boot_tx_ap.connect(sb.boot_imp);

        // Connect monitors -> functional coverage
        uart_agt.tx_ap.connect(cov.uart_tx_imp);
        uart_agt.rx_ap.connect(cov.uart_rx_imp);
        gpio_agt.ap.connect(cov.gpio_imp);
        spi_agt.ap.connect(cov.spi_imp);
        tap_agt.ap.connect(cov.tap_imp);
        boot_tx_ap.connect(cov.boot_imp);
    endfunction
endclass

`endif
