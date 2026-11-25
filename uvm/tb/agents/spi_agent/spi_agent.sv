// =============================================================================
// Class       : spi_agent
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// =============================================================================
`ifndef SPI_AGENT_SV
`define SPI_AGENT_SV

class spi_agent extends uvm_agent;
    `uvm_component_utils(spi_agent)

    soc_env_cfg   cfg;
    spi_driver    driver;
    spi_sequencer sequencer;
    spi_monitor   monitor;

    uvm_analysis_port #(spi_item) ap;

    function new(string name = "spi_agent", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("SPI_AGT", "Failed to get soc_env_cfg from uvm_config_db")
        end
        monitor = spi_monitor::type_id::create("monitor", this);
        if (cfg.spi_is_active == UVM_ACTIVE) begin
            driver    = spi_driver::type_id::create("driver", this);
            sequencer = spi_sequencer::type_id::create("sequencer", this);
        end
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        ap = monitor.ap;
        if (cfg.spi_is_active == UVM_ACTIVE) begin
            driver.seq_item_port.connect(sequencer.seq_item_export);
        end
    endfunction
endclass

`endif
