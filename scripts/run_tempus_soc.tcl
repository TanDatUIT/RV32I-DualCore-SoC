# ==============================================================================
# run_tempus_soc.tcl - Tempus STA sign-off on the post-route netlist + SPEF
# Project : Chuyen de VM1 - Physical Design Final Project
# Design  : soc_top (GPDK45, slow 1.0 V / 125 C corner)
#
# Usage (from the project root, after run_innovus_soc.tcl):
#   tempus -no_gui -files scripts/run_tempus_soc.tcl \
#          -log reports/pnr/tempus.log < /dev/null
#
# Inputs : outputs/soc_final_pr.v, outputs/soc_top.spef, sdc/soc.sdc
# Outputs: reports/pnr/tempus/tempus_*.rpt
# ==============================================================================

set DESIGN soc_top
set SCRIPT_DIR [file dirname [file normalize [info script]]]
set SOC_ROOT   [file normalize [file join $SCRIPT_DIR ..]]
set OUT_DIR    $SOC_ROOT/outputs
set RPT        $SOC_ROOT/reports/pnr/tempus

if {[info exists ::env(PDK)]} {
    set PDK $::env(PDK)
} elseif {[info exists ::env(PDK_ROOT)]} {
    set PDK $::env(PDK_ROOT)
} else {
    set PDK [file join $::env(HOME) PDK_GPDK45]
}

file mkdir $RPT

set netlist $OUT_DIR/${DESIGN}_final_pr.v
if {![file exists $netlist]} { set netlist $OUT_DIR/soc_syn.v }

set spef $OUT_DIR/$DESIGN.spef
if {![file exists $spef]} {
    puts "WARN: $spef not found - running without parasitics (net delay = 0)"
}

puts ">>> (TEMPUS) libraries"
read_liberty $PDK/lib/slow_vdd1v0_basiccells.lib
read_liberty $PDK/lib/sram_2k_macro.lib

puts ">>> (TEMPUS) netlist + SDC + SPEF"
read_verilog $netlist
read_sdc     $SOC_ROOT/sdc/soc.sdc
if {[file exists $spef]} {
    read_spef $spef
}

set_propagated_clock [all_clocks]

# Sign-off OCV derating and CRPR / SI-aware analysis
catch { set_timing_derate -late  1.10 }
catch { set_timing_derate -early 0.90 }
catch { set_analysis_mode -cppr both }
catch { set_delay_calculation -si true }

update_timing

puts ">>> (TEMPUS) reports"
report_timing      -max_paths 30 > $RPT/tempus_timing.rpt
report_timing      -max_paths 30 -early > $RPT/tempus_timing_hold.rpt
report_constraint  -all_violators > $RPT/tempus_viol.rpt
catch { report_power > $RPT/tempus_power.rpt }

puts "=============================================================="
puts ">>> TEMPUS DONE. Reports: $RPT"
puts "=============================================================="
exit
