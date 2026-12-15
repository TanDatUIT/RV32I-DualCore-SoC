// =============================================================================
// Package     : soc_uvm_pkg
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Master UVM verification package assembling all TLM items,
//               configuration, agents, scoreboard, functional coverage,
//               sequences, and tests in clean dependency order.
// =============================================================================
`timescale 1ns / 1ps

package soc_uvm_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    // Declare shared analysis_imp suffixes once across the package
    `ifndef SOC_ANALYSIS_IMP_DECLS
    `define SOC_ANALYSIS_IMP_DECLS
    `uvm_analysis_imp_decl(_uart_tx)
    `uvm_analysis_imp_decl(_uart_rx)
    `uvm_analysis_imp_decl(_gpio)
    `uvm_analysis_imp_decl(_spi)
    `uvm_analysis_imp_decl(_tap)
    `uvm_analysis_imp_decl(_boot)
    `endif

    // 1. TLM Sequence Items
    `include "uart_frame_item.sv"
    `include "gpio_item.sv"
    `include "spi_item.sv"
    `include "bus_tap_item.sv"
    `include "boot_tx_item.sv"

    // 2. Environment Configuration
    `include "soc_env_cfg.sv"

    // 3. Agents (UART, GPIO, SPI, White-Box System Tap)
    `include "uart_sequencer.sv"
    `include "uart_driver.sv"
    `include "uart_monitor.sv"
    `include "uart_agent.sv"

    `include "gpio_sequencer.sv"
    `include "gpio_driver.sv"
    `include "gpio_monitor.sv"
    `include "gpio_agent.sv"

    `include "spi_sequencer.sv"
    `include "spi_driver.sv"
    `include "spi_monitor.sv"
    `include "spi_agent.sv"

    `include "sys_tap_monitor.sv"
    `include "sys_tap_agent.sv"

    // 4. Scoreboard, Functional Coverage, Environment
    `include "soc_scoreboard.sv"
    `include "soc_coverage.sv"
    `include "soc_env.sv"

    // 5. Reusable Sequences
    `include "uart_boot_seq.sv"
    `include "gpio_stimulus_seq.sv"
    `include "spi_responder_seq.sv"

    // 6. UVM Tests
    `include "soc_base_test.sv"
    `include "soc_full_selfcheck_test.sv"
    `include "soc_bootloader_test.sv"
    `include "soc_random_stress_test.sv"
    `include "soc_cov_closure_test.sv"

endpackage
