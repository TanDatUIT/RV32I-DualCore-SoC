// =============================================================================
// Class       : soc_env_cfg
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Central UVM environment configuration object.
// =============================================================================
`ifndef SOC_ENV_CFG_SV
`define SOC_ENV_CFG_SV

class soc_env_cfg extends uvm_object;
    // UART timing parameter matching soc_top #(.PR_UART_CLKS_PER_BIT(16))
    int unsigned clks_per_bit;

    // Firmware hex image paths (relative to uvm/sim or overridden via plusargs)
    string       firmware_hex;
    string       app_hex;

    // SPI responder mode: 1 = zero-delay loopback (MOSI->MISO), 0 = active driver
    bit          spi_loopback_en;

    // Agent active/passive configuration
    uvm_active_passive_enum uart_is_active;
    uvm_active_passive_enum gpio_is_active;
    uvm_active_passive_enum spi_is_active;

    // Scoreboard / coverage feature toggles
    bit          enable_scoreboard;
    bit          enable_coverage;
    bit          check_uart_boot;
    bit          expect_wdt_reset;

    // Simulation timeouts
    time         global_timeout;
    int unsigned max_poll_cycles;

    // Virtual interface handles
    virtual soc_pin_if pin_vif;
    virtual soc_tap_if tap_vif;

    `uvm_object_utils_begin(soc_env_cfg)
        `uvm_field_int(clks_per_bit,      UVM_ALL_ON | UVM_DEC)
        `uvm_field_string(firmware_hex,   UVM_ALL_ON)
        `uvm_field_string(app_hex,        UVM_ALL_ON)
        `uvm_field_int(spi_loopback_en,   UVM_ALL_ON)
        `uvm_field_enum(uvm_active_passive_enum, uart_is_active, UVM_ALL_ON)
        `uvm_field_enum(uvm_active_passive_enum, gpio_is_active, UVM_ALL_ON)
        `uvm_field_enum(uvm_active_passive_enum, spi_is_active,  UVM_ALL_ON)
        `uvm_field_int(enable_scoreboard, UVM_ALL_ON)
        `uvm_field_int(enable_coverage,   UVM_ALL_ON)
        `uvm_field_int(check_uart_boot,   UVM_ALL_ON)
        `uvm_field_int(expect_wdt_reset,  UVM_ALL_ON)
        `uvm_field_int(max_poll_cycles,   UVM_ALL_ON | UVM_DEC)
    `uvm_object_utils_end

    function new(string name = "soc_env_cfg");
        super.new(name);
        clks_per_bit      = 16;
        firmware_hex      = "../../firmware/tests/soc_full_test.hex";
        app_hex           = "../../firmware/apps/app_update.hex";
        spi_loopback_en   = 1'b1;
        uart_is_active    = UVM_ACTIVE;
        gpio_is_active    = UVM_ACTIVE;
        spi_is_active     = UVM_ACTIVE;
        enable_scoreboard = 1'b1;
        enable_coverage   = 1'b1;
        check_uart_boot   = 1'b0;
        expect_wdt_reset  = 1'b0;
        global_timeout    = 10ms;
        max_poll_cycles   = 100000;
    endfunction
endclass

`endif
