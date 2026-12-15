# ==============================================================================
# run_innovus_fp7_opt.tcl - Placement & DRV-Optimized PnR Flow (FP7_opt_u65)
# Project : Chuyen de VM1 - Physical Design Final Project (Cadence GPDK 45nm)
# Improvements over FP6_icg_u65:
#   1) Remove 2um dead sliver between SRAM macros and core edge (align to 8um halo)
#   2) Add 55% partial placement blockage in SRAM Metal3 pin-exit & central channel
#   3) Align SPI I/O pins to Top edge (near peripheral corridor) instead of Bottom
#   4) Add soft placement guides (createInstGroup -guide) for CPU0/CPU1/Accel/Bus+DMA
#   5) High wirelength effort + 0.23ns max_tran guardband + final postRoute -drv pass
# ==============================================================================

set DESIGN     soc_top
set SCRIPT_DIR [file dirname [file normalize [info script]]]
set SOC_ROOT   [file normalize [file join $SCRIPT_DIR ..]]

set RUN_TAG "FP7_opt_u65"
if {[info exists ::env(SOC_RUN_TAG)] && $::env(SOC_RUN_TAG) ne ""} {
    set RUN_TAG $::env(SOC_RUN_TAG)
}

set TARGET_UTIL 0.65
if {[info exists ::env(SOC_UTIL)] && $::env(SOC_UTIL) ne ""} {
    set TARGET_UTIL $::env(SOC_UTIL)
}

set WORK     $SOC_ROOT/work_pnr/area_sweep/$RUN_TAG
set DBS      $WORK/DBS
set OUT_DIR  $SOC_ROOT/outputs/area_sweep/$RUN_TAG
set RPT_ROOT $SOC_ROOT/reports/pnr/area_sweep/$RUN_TAG

set NETLIST_IN $SOC_ROOT/outputs/soc_syn_icg.v
if {[info exists ::env(SOC_NETLIST)] && $::env(SOC_NETLIST) ne ""} {
    set NETLIST_IN $::env(SOC_NETLIST)
}

if {![info exists ::env(SOC_SDC)] || $::env(SOC_SDC) eq ""} {
    set ::env(SOC_SDC) $SOC_ROOT/outputs/soc_syn_icg.sdc
}

if {[info exists ::env(PDK)]} {
    set PDK_ROOT $::env(PDK)
} elseif {[info exists ::env(PDK_ROOT)]} {
    set PDK_ROOT $::env(PDK_ROOT)
} elseif {[file exists [file join $::env(HOME) PDK_GPDK45]]} {
    set PDK_ROOT [file join $::env(HOME) PDK_GPDK45]
} else {
    set PDK_ROOT /home/s23520574/PDK_GPDK45
}
set ::env(PDK)      $PDK_ROOT
set ::env(PDK_ROOT) $PDK_ROOT
set ::env(SOC_ROOT) $SOC_ROOT

foreach d [list $WORK $DBS $OUT_DIR \
                $RPT_ROOT/floorplan $RPT_ROOT/placement $RPT_ROOT/cts \
                $RPT_ROOT/route $RPT_ROOT/signoff] {
    file mkdir $d
}

if {![file exists $NETLIST_IN]} {
    error "Missing $NETLIST_IN"
}

puts "=============================================================="
puts "\[innovus-fp7\] SOC_ROOT    = $SOC_ROOT"
puts "\[innovus-fp7\] PDK_ROOT    = $PDK_ROOT"
puts "\[innovus-fp7\] RUN_TAG     = $RUN_TAG"
puts "\[innovus-fp7\] TARGET_UTIL = $TARGET_UTIL"
puts "\[innovus-fp7\] NETLIST_IN  = $NETLIST_IN"
puts "\[innovus-fp7\] SOC_SDC     = $::env(SOC_SDC)"
puts "=============================================================="

setMultiCpuUsage -localCpu 4

# ------------------------------------------------------------------------------
# 1. init_design (2-corner MMMC: Slow Setup + Fast Hold)
# ------------------------------------------------------------------------------
set init_verilog   $NETLIST_IN
set init_top_cell  $DESIGN
set init_lef_file  [list \
    $PDK_ROOT/lef/gsclib045_tech.lef \
    $PDK_ROOT/lef/gsclib045_macro.lef \
    $PDK_ROOT/lef/sram_2k_macro.lef]
set init_mmmc_file $SOC_ROOT/scripts/soc.view
set init_pwr_net   VDD
set init_gnd_net   VSS

init_design
report_clocks

# ------------------------------------------------------------------------------
# 2. Optimized Floorplan: Dual-SRAM + Partial Blockage + Aligned Pins + Guides
# ------------------------------------------------------------------------------
floorPlan -site CoreSite -r 1.0 $TARGET_UTIL 15 15 15 15

set core_box [dbGet top.fPlan.coreBox]
while {[llength $core_box] == 1 && [llength [lindex $core_box 0]] > 1} {
    set core_box [lindex $core_box 0]
}
set core_x1 [lindex $core_box 0]
set core_y1 [lindex $core_box 1]
set core_x2 [lindex $core_box 2]
set core_y2 [lindex $core_box 3]
puts "\[innovus-fp7\] core box = $core_x1 $core_y1 $core_x2 $core_y2"

set MACRO_W 80.0
set MACRO_H 100.0
set HALO    8.0

set macro_ptrs [dbGet -p2 top.insts.cell.name sram_2k_macro]
if {[llength $macro_ptrs] == 0} {
    error "No sram_2k_macro instances found in netlist"
}

set core_w [expr {$core_x2 - $core_x1}]
set isram_x2 [expr {$core_x1 + $HALO + $MACRO_W}]
set dsram_x1 [expr {$core_x2 - $HALO - $MACRO_W}]
set sram_y1  [expr {$core_y2 - $HALO - $MACRO_H}]

set idx 0
foreach ptr $macro_ptrs {
    set m_name [dbGet $ptr.name]
    set my $sram_y1
    if {[llength $macro_ptrs] >= 2} {
        if {[string match "*isram*" $m_name] || ($idx == 0 && ![string match "*dsram*" $m_name])} {
            set mx [expr {$core_x1 + $HALO}]
        } else {
            set mx [expr {$core_x2 - $HALO - $MACRO_W}]
            if {$core_w < [expr {2.0 * $MACRO_W + 30.0}]} {
                set my [expr {$core_y1 + $HALO}]
            }
        }
    } else {
        set mx [expr {$core_x1 + $HALO}]
    }
    set mx [expr {round($mx / 0.2)  * 0.2}]
    set my [expr {round($my / 1.71) * 1.71}]

    placeInstance $m_name [list $mx $my] R0 -fixed
    addHaloToBlock $HALO $HALO $HALO $HALO $m_name
    createPlaceBlockage -type hard \
        -box [list $mx $my [expr {$mx + $MACRO_W}] [expr {$my + $MACRO_H}]] \
        -name "SRAM_MACRO_BLOCK_$idx"
    puts "\[innovus-fp7\] Macro #$idx ($m_name) placed at ($mx, $my) R0 with ${HALO}um halo"
    if {$idx == 0} { set isram_x2 [expr {$mx + $MACRO_W}]; set sram_y1 $my }
    if {$idx == 1} { set dsram_x1 $mx }
    incr idx
}

# Partial density blockage (55%) under SRAM Metal3 signal pins & central corridor
set chan_x1 [expr {$isram_x2 + $HALO}]
set chan_x2 [expr {$dsram_x1 - $HALO}]
set pin_exit_y1 [expr {$sram_y1 - $HALO - 12.0}]
if {$chan_x2 > $chan_x1} {
    createPlaceBlockage -type partial -density 55 \
        -box [list $chan_x1 $pin_exit_y1 $chan_x2 [expr {$core_y2 - 2.0}]] \
        -name "SRAM_CENTRAL_CHANNEL_PARTIAL"
}
createPlaceBlockage -type partial -density 60 \
    -box [list $core_x1 $pin_exit_y1 [expr {$isram_x2 + $HALO}] [expr {$sram_y1 - $HALO}]] \
    -name "ISRAM_PIN_EXIT_PARTIAL"
createPlaceBlockage -type partial -density 60 \
    -box [list [expr {$dsram_x1 - $HALO}] $pin_exit_y1 $core_x2 [expr {$sram_y1 - $HALO}]] \
    -name "DSRAM_PIN_EXIT_PARTIAL"

# Aligned I/O pins: move SPI to Top edge near peripheral cluster
editPin -pin {i_clk i_resetn i_uart_rxd o_uart_txd o_wdt_rst} -edge 0 -spreadType SIDE -layer 3
editPin -pin {o_spi_sclk o_spi_mosi i_spi_miso o_spi_cs_n}    -edge 1 -spreadType SIDE -layer 3
editPin -pin {o_gpio_out[*] o_gpio_oe[*]}                     -edge 2 -spreadType SIDE -layer 3
editPin -pin {i_gpio_in[*]}                                   -edge 3 -spreadType SIDE -layer 3

# Soft placement guides for cohesive module clustering near connected SRAMs
set mid_x [expr {($core_x1 + $core_x2) / 2.0}]
set top_logic_y [expr {$sram_y1 - $HALO - 6.0}]

proc add_soft_guide {grp_name patterns box_coords} {
    set insts {}
    foreach pat $patterns {
        set found [dbGet -e top.insts.name $pat]
        if {[llength $found] > 0} {
            lappend insts {*}$found
        }
    }
    if {[llength $insts] > 0} {
        createInstGroup $grp_name -guide $box_coords
        addInstToInstGroup $grp_name $insts
        puts "\[innovus-fp7\] Guide $grp_name ([llength $insts] insts) -> $box_coords"
    }
}

add_soft_guide "grp_cpu0"    [list "u_cpu0_*"]            [list $core_x1 $core_y1 [expr {$mid_x - 10.0}] $top_logic_y]
add_soft_guide "grp_cpu1"    [list "u_cpu1_*"]            [list [expr {$core_x1 + 55.0}] $core_y1 [expr {$core_x2 - 70.0}] $top_logic_y]
add_soft_guide "grp_accel"   [list "u_accel_*"]           [list [expr {$mid_x + 10.0}] $core_y1 $core_x2 $top_logic_y]
add_soft_guide "grp_bus_dma" [list "u_bus_*" "u_dma_*"]   [list $chan_x1 [expr {$sram_y1 - 30.0}] $chan_x2 [expr {$core_y2 - 8.0}]]

saveDesign $DBS/floorplan.enc

# ------------------------------------------------------------------------------
# 3. Power planning (PDN)
# ------------------------------------------------------------------------------
clearGlobalNets
globalNetConnect VDD -type pgpin -pin VDD -inst * -override
globalNetConnect VSS -type pgpin -pin VSS -inst * -override
globalNetConnect VDD -type tiehi -inst * -override
globalNetConnect VSS -type tielo -inst * -override

addRing -nets {VDD VSS} -type core_rings -follow core \
    -layer {top Metal11 bottom Metal11 left Metal10 right Metal10} \
    -width 3.0 -spacing 1.5 -offset 2.0

addRing -nets {VDD VSS} -type block_rings -around each_block \
    -layer {top Metal5 bottom Metal5 left Metal6 right Metal6} \
    -width 2.0 -spacing 1.0 -offset 1.5

setAddStripeMode -stacked_via_top_layer Metal11
setAddStripeMode -stacked_via_bottom_layer Metal8
addStripe -nets {VDD VSS} -layer Metal8 -direction vertical \
    -width 1.0 -spacing 0.6 -set_to_set_distance 25.0 \
    -start_from left -start_offset 12.0 \
    -stacked_via_top_layer Metal11 -stacked_via_bottom_layer Metal7

addStripe -nets {VDD VSS} -layer Metal9 -direction horizontal \
    -width 1.0 -spacing 0.6 -set_to_set_distance 25.0 \
    -start_from bottom -start_offset 12.0

sroute -connect {corePin blockPin floatingStripe} \
    -layerChangeRange {Metal1 Metal11} \
    -corePinTarget {firstAfterRowEnd} \
    -blockPinTarget {nearestTarget} \
    -floatingStripeTarget {ring} \
    -allowJogging 1 -allowLayerChange 1 \
    -crossoverViaLayerRange {Metal1 Metal11} \
    -nets {VDD VSS}

verifyConnectivity -type special -error 1000 -warning 50 \
    -report $RPT_ROOT/floorplan/pdn_connectivity.rpt
verify_drc -limit 1000 -report $RPT_ROOT/floorplan/pdn_drc.rpt

saveDesign $DBS/powerplan.enc

# ------------------------------------------------------------------------------
# 4. Placement & Pre-CTS Opt (with DRV fix + 0.23 ns max_tran guardband)
# ------------------------------------------------------------------------------
setPlaceMode -place_design_floorplan_mode false
setPlaceMode -place_global_cong_effort high
setPlaceMode -place_global_timing_effort high
setPlaceMode -place_detail_wire_length_opt_effort high

setOptMode -fixDRC true -fixFanoutLoad true -effort high

set_interactive_constraint_modes [all_constraint_modes -active]
set_max_transition 0.23 [current_design]
set_interactive_constraint_modes {}

place_opt_design

checkPlace -verbose > $RPT_ROOT/placement/checkPlace.rpt
reportCongestion -overflow > $RPT_ROOT/placement/congestion.rpt
timeDesign -preCTS -expandedViews -outDir $RPT_ROOT/placement -prefix prects

saveDesign $DBS/placement.enc

# ------------------------------------------------------------------------------
# 5. Clock Tree Synthesis (CCOpt) & Post-CTS Closure
# ------------------------------------------------------------------------------
catch { set_ccopt_property target_skew 0.08 }
catch { set_ccopt_property -net_type trunk target_max_trans 0.12 }

create_ccopt_clock_tree_spec
ccopt_design

report_ccopt_clock_trees -file $RPT_ROOT/cts/clock_trees.rpt
report_ccopt_skew_groups   -file $RPT_ROOT/cts/skew_groups.rpt

optDesign -postCTS
timeDesign -postCTS -outDir $RPT_ROOT/cts -prefix postcts_setup
optDesign -postCTS -hold
timeDesign -postCTS -hold -outDir $RPT_ROOT/cts -prefix postcts_hold

checkPlace -verbose > $RPT_ROOT/cts/checkPlace.rpt
saveDesign $DBS/cts.enc

# ------------------------------------------------------------------------------
# 6. NanoRoute (Timing + SI Driven) & Post-Route Closure (DRV-clean pass last!)
# ------------------------------------------------------------------------------
setAnalysisMode -analysisType onChipVariation -cppr both
setNanoRouteMode -quiet -routeWithTimingDriven true
setNanoRouteMode -quiet -routeWithSiDriven true
setNanoRouteMode -quiet -routeSiEffort high
setNanoRouteMode -quiet -drouteFixAntenna true
setNanoRouteMode -quiet -droutePostRouteSwapVia multiCut
setNanoRouteMode -quiet -drouteEndIteration 20

routeDesign

# Order: Setup -> Hold -> DRV (guardband 0.23) -> final incremental Setup/Hold/DRV
optDesign -postRoute -setup
optDesign -postRoute -hold
optDesign -postRoute -drv
optDesign -postRoute -setup
optDesign -postRoute -hold
optDesign -postRoute -drv

# Export LEC-friendly netlist BEFORE inserting physical filler cells
saveNetlist $OUT_DIR/${DESIGN}_pnr_lec.v

addFiller -cell {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1} -prefix FILLER

verify_drc -limit 1000 -report $RPT_ROOT/route/drc.rpt
if {[catch { ecoRoute -fix_drc } err]} {
    puts "WARN: ecoRoute -fix_drc failed: $err"
}
verify_drc -limit 1000 -report $RPT_ROOT/route/drc_fixed.rpt
verifyConnectivity -type all -report $RPT_ROOT/route/connectivity.rpt
verifyProcessAntenna -reportfile $RPT_ROOT/route/antenna.rpt -error 1000

timeDesign -postRoute      -outDir $RPT_ROOT/route -prefix postroute_setup
timeDesign -postRoute -hold -outDir $RPT_ROOT/route -prefix postroute_hold

saveDesign $DBS/routed.enc

# ------------------------------------------------------------------------------
# 7. Sign-off: Restore PDK 0.28 ns limit, Extract RC, SPEF, OCV+SI STA, GDSII
# ------------------------------------------------------------------------------
set_interactive_constraint_modes [all_constraint_modes -active]
set_max_transition 0.28 [current_design]
set_interactive_constraint_modes {}

setExtractRCMode -engine postRoute -effortLevel low
extractRC
rcOut -spef $OUT_DIR/$DESIGN.spef

if {[catch { setDelayCalMode -engine aae -SIAware true } err]} {
    puts "WARN: SI-aware AAE unavailable ($err), falling back to non-SI AAE"
    catch { setDelayCalMode -engine aae -SIAware false }
}
setAnalysisMode -analysisType onChipVariation -cppr both

timeDesign -postRoute -pathReports -drvReports -slackReports -numPaths 50 \
    -prefix signoff_setup -outDir $RPT_ROOT/signoff
timeDesign -postRoute -hold -pathReports -slackReports -numPaths 50 \
    -prefix signoff_hold  -outDir $RPT_ROOT/signoff

summaryReport -noHtml -outfile $RPT_ROOT/signoff/design_summary.rpt
reportDensity > $RPT_ROOT/signoff/density.rpt
report_power  -outfile $RPT_ROOT/signoff/power.rpt
report_constraint -all_violators > $RPT_ROOT/signoff/constraint_violators.rpt

catch {
    saveNetlist $OUT_DIR/${DESIGN}_final_pr.v \
        -includePhysicalCell {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1}
}
if {![file exists $OUT_DIR/${DESIGN}_final_pr.v]} {
    saveNetlist $OUT_DIR/${DESIGN}_final_pr.v
}
defOut -floorplan -netlist -routing $OUT_DIR/${DESIGN}_final.def
catch { write_sdf $OUT_DIR/${DESIGN}.sdf }

set map_file $PDK_ROOT/gpdk045.map
if {![file exists $map_file]} { set map_file $PDK_ROOT/streamOut.map }
streamOut $OUT_DIR/$DESIGN.gds \
    -mapFile $map_file -libName DesignLib -structureName $DESIGN \
    -mode ALL -units 2000

saveDesign $DBS/signoff.enc

puts "=============================================================="
puts ">>> INNOVUS FP7_opt_u65 DONE"
puts ">>> Netlist (GLS) : $OUT_DIR/${DESIGN}_final_pr.v"
puts ">>> Netlist (LEC) : $OUT_DIR/${DESIGN}_pnr_lec.v"
puts ">>> SPEF          : $OUT_DIR/$DESIGN.spef"
puts ">>> DEF           : $OUT_DIR/${DESIGN}_final.def"
puts ">>> GDSII         : $OUT_DIR/$DESIGN.gds"
puts ">>> Reports       : $RPT_ROOT"
puts "=============================================================="
exit
