// =============================================================================
// Class       : spi_driver
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : Active SPI slave responder supporting zero-delay loopback mode
//               and scripted/random MISO responses across all 4 (CPOL, CPHA).
// =============================================================================
`ifndef SPI_DRIVER_SV
`define SPI_DRIVER_SV

class spi_driver extends uvm_driver #(spi_item);
    `uvm_component_utils(spi_driver)

    soc_env_cfg        cfg;
    virtual soc_pin_if pin_vif;
    virtual soc_tap_if tap_vif;

    function new(string name = "spi_driver", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(soc_env_cfg)::get(this, "", "soc_env_cfg", cfg)) begin
            `uvm_fatal("SPI_DRV", "Failed to get soc_env_cfg from uvm_config_db")
        end
        pin_vif = cfg.pin_vif;
        tap_vif = cfg.tap_vif;
        if (pin_vif == null || tap_vif == null) begin
            `uvm_fatal("SPI_DRV", "pin_vif or tap_vif is null in soc_env_cfg")
        end
    endfunction

    virtual task run_phase(uvm_phase phase);
        spi_item req;
        logic    prev_sclk;
        logic    cpol, cpha;
        int      bit_idx;

        pin_vif.spi_loopback_en = cfg.spi_loopback_en;
        pin_vif.spi_miso_drv    = 1'b0;

        forever begin
            seq_item_port.get_next_item(req);

            if (req.use_loopback) begin
                pin_vif.spi_loopback_en = 1'b1;
                @(posedge pin_vif.clk);
                seq_item_port.item_done();
                continue;
            end

            // Active slave responder mode: drive scripted/random MISO byte
            pin_vif.spi_loopback_en = 1'b0;

            // Wait for CS_n active-low assertion while out of reset
            do begin
                @(posedge pin_vif.clk);
            end while (pin_vif.resetn !== 1'b1 || pin_vif.o_spi_cs_n !== 1'b0);

            cpol      = tap_vif.spi_cpol;
            cpha      = tap_vif.spi_cpha;
            prev_sclk = pin_vif.o_spi_sclk;
            bit_idx   = 7;

            if (!cpha) begin
                // CPHA=0: MSB valid before first leading edge
                pin_vif.spi_miso_drv = req.miso_byte[7];
                bit_idx = 6;
            end

            while (pin_vif.resetn === 1'b1 && pin_vif.o_spi_cs_n === 1'b0) begin
                @(posedge pin_vif.clk);
                if (!cpha) begin
                    // Shift next bit out on trailing edge
                    if ((prev_sclk !== cpol) && (pin_vif.o_spi_sclk === cpol)) begin
                        if (bit_idx >= 0) begin
                            pin_vif.spi_miso_drv = req.miso_byte[bit_idx];
                            bit_idx--;
                        end
                    end
                end else begin
                    // CPHA=1: shift bit out on leading edge
                    if ((prev_sclk === cpol) && (pin_vif.o_spi_sclk !== cpol)) begin
                        if (bit_idx >= 0) begin
                            pin_vif.spi_miso_drv = req.miso_byte[bit_idx];
                            bit_idx--;
                        end
                    end
                end
                prev_sclk = pin_vif.o_spi_sclk;
            end

            seq_item_port.item_done();
        end
    endtask
endclass

`endif
