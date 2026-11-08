# ==============================================================================
# soc.sdc - Timing constraints for the RV32I SoC (soc_top)
# Project : Chuyen de VM1 - Physical Design Final Project (Cadence GPDK 45nm)
# ------------------------------------------------------------------------------
# Single clock domain on port `i_clk`.
#   default 100 MHz (10.0 ns)   -> requirement f >= 50 MHz
#   200 MHz (5.0 ns)            -> export SOC_CLK_PERIOD=5.0 before running
#   150 MHz (6.667 ns)          -> export SOC_CLK_PERIOD=6.667
#
# Ports: i_clk, i_resetn, i_uart_rxd, i_gpio_in[15:0],
#        o_uart_txd, o_gpio_out[15:0], o_gpio_oe[15:0]
# ==============================================================================

set_units -time ns -capacitance pF

# ------------------------------------------------------------------------------
# 1. Clock definition
# ------------------------------------------------------------------------------
if {[info exists ::env(SOC_CLK_PERIOD)]} {
    set SOC_PERIOD $::env(SOC_CLK_PERIOD)
} else {
    set SOC_PERIOD 10.0
}
set SOC_HALF [expr {$SOC_PERIOD / 2.0}]

create_clock -name clk -period $SOC_PERIOD -waveform [list 0.0 $SOC_HALF] \
    [get_ports i_clk]

# ------------------------------------------------------------------------------
# 2. Clock quality
#    uncertainty = PLL jitter + OCV + skew budget (1.5 % setup / 0.5 % hold)
#    latency     = source insertion delay + on-chip network delay
# ------------------------------------------------------------------------------
set_clock_uncertainty -setup [expr {$SOC_PERIOD * 0.015}] [get_clocks clk]
set_clock_uncertainty -hold  [expr {$SOC_PERIOD * 0.005}] [get_clocks clk]

set_clock_transition 0.08 [get_clocks clk]

catch { set_clock_latency -source 0.50 [get_clocks clk] }
catch { set_clock_latency          0.30 [get_clocks clk] }

# ------------------------------------------------------------------------------
# 3. Input / output delays (peripheral interfaces)
# ------------------------------------------------------------------------------
# UART is an asynchronous serial link sampled by a 3-stage synchroniser, so the
# board-level delay only bounds the I/O path, it is not a functional parameter.
set_input_delay  -clock clk -max 1.00 [get_ports i_uart_rxd]
set_input_delay  -clock clk -min 0.20 [get_ports i_uart_rxd]
set_output_delay -clock clk -max 1.00 [get_ports o_uart_txd]
set_output_delay -clock clk -min 0.20 [get_ports o_uart_txd]

# GPIO parallel port
set_input_delay  -clock clk -max 1.00 [get_ports {i_gpio_in[*]}]
set_input_delay  -clock clk -min 0.20 [get_ports {i_gpio_in[*]}]
set_output_delay -clock clk -max 1.00 [get_ports {o_gpio_out[*]}]
set_output_delay -clock clk -min 0.20 [get_ports {o_gpio_out[*]}]
set_output_delay -clock clk -max 1.00 [get_ports {o_gpio_oe[*]}]
set_output_delay -clock clk -min 0.20 [get_ports {o_gpio_oe[*]}]

# Asynchronous reset, resynchronised inside the design
set_false_path -from [get_ports i_resetn]

# ------------------------------------------------------------------------------
# 4. Drive strength and load of the external pins
# ------------------------------------------------------------------------------
set_driving_cell -lib_cell INVX2 -pin Y \
    [remove_from_collection [all_inputs] [get_ports i_clk]]
set_load 0.05 [all_outputs]

# ------------------------------------------------------------------------------
# 5. Library design rules
# ------------------------------------------------------------------------------
set_max_transition 0.28 [current_design]
set_max_capacitance 0.25 [current_design]
set_max_fanout 32 [current_design]

# ------------------------------------------------------------------------------
# 6. Notes
# ------------------------------------------------------------------------------
# CRPR / SI-aware analysis is enabled from the tool side
# (Innovus: setAnalysisMode -analysisType onChipVariation -cppr both) so this
# file stays portable between Genus, Innovus and Tempus.

# End of soc.sdc
