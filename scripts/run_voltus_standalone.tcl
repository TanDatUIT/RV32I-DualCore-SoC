# ==============================================================================
# run_voltus_standalone.tcl - Voltus 23.14 Standalone Static IR-Drop Sign-off
# Project : Chuyen de VM1 - Physical Design Final Project
# Design  : soc_top (GPDK45: slow_vdd1v0_basiccells 0.9V + sram_2k_macro)
#
# Usage on vm1:
#   /home/eda/cadence/SSV231/tools/bin/voltus -nowin \
#       -files scripts/run_voltus_standalone.tcl \
#       -log /tmp/voltus_soc/<tag>/voltus.log
#
# Environment variable overrides:
#   VOLTUS_TAG       : Run tag (default: base55)
#   VOLTUS_NETLIST   : Post-PnR Verilog netlist with fillers
#   VOLTUS_DEF       : Final routed DEF with SPECIALNETS PDN
#   VOLTUS_SDC       : Timing constraints SDC
#   VOLTUS_SPEF      : Extracted RC parasitics SPEF
#   VOLTUS_OUT_DIR   : Output working directory (default: /tmp/voltus_soc/$TAG)
#   VOLTUS_PGV_DIR   : Shared PGV library directory (default: /tmp/voltus_soc/pgv_lib)
#   VOLTUS_ACTIVITY  : Default switching activity (default: 0.20, matches Innovus)
#   VOLTUS_VDD       : VDD supply voltage in V (default: 0.9, matches slow .lib)
#   QRC_TECH         : Extraction qrcTechFile path
#   PDK              : GPDK45 PDK directory (default: $HOME/PDK_GPDK45)
# ==============================================================================

set DESIGN soc_top
set SCRIPT_DIR [file dirname [file normalize [info script]]]
set SOC_ROOT   [file normalize [file join $SCRIPT_DIR ..]]

proc get_env_default {name default_val} {
    if {[info exists ::env($name)] && $::env($name) ne ""} {
        return $::env($name)
    }
    return $default_val
}

set PDK       [get_env_default PDK [file join $::env(HOME) PDK_GPDK45]]
set QRC_TECH  [get_env_default QRC_TECH "/home/eda/library/cadence/gpdk045_v_6_0/qrc/typical/qrcTechFile"]
set TAG       [get_env_default VOLTUS_TAG "base55"]
set NETLIST   [get_env_default VOLTUS_NETLIST "$SOC_ROOT/outputs/soc_top_final_pr.v"]
set DEF_FILE  [get_env_default VOLTUS_DEF "$SOC_ROOT/outputs/soc_top_final.def"]
set SDC_FILE  [get_env_default VOLTUS_SDC "$SOC_ROOT/outputs/soc_syn.sdc"]
set SPEF_FILE [get_env_default VOLTUS_SPEF "$SOC_ROOT/outputs/soc_top.spef"]
set OUT_DIR   [get_env_default VOLTUS_OUT_DIR "/tmp/voltus_soc/$TAG"]
set PGV_DIR   [get_env_default VOLTUS_PGV_DIR "/tmp/voltus_soc/pgv_lib"]
set ACTIVITY  [get_env_default VOLTUS_ACTIVITY "0.20"]
set VDD_VOLT  [get_env_default VOLTUS_VDD "0.9"]

# 5% IR-drop / ground-bounce sign-off thresholds
set DROP_LIMIT [expr {$VDD_VOLT * 0.05}]
set VDD_THRESH [expr {$VDD_VOLT - $DROP_LIMIT}]
set VSS_THRESH $DROP_LIMIT

file mkdir $OUT_DIR
file mkdir $PGV_DIR

puts "=============================================================="
puts ">>> VOLTUS 23.14 STATIC IR-DROP SIGNOFF: $DESIGN ($TAG)"
puts ">>> Netlist  : $NETLIST"
puts ">>> DEF      : $DEF_FILE"
puts ">>> SDC      : $SDC_FILE"
puts ">>> SPEF     : $SPEF_FILE"
puts ">>> QRC Tech : $QRC_TECH"
puts ">>> VDD      : ${VDD_VOLT} V (5% drop thresh = ${DROP_LIMIT} V)"
puts ">>> Activity : $ACTIVITY (input_activity & seq_activity)"
puts ">>> Out Dir  : $OUT_DIR"
puts ">>> PGV Dir  : $PGV_DIR"
puts "=============================================================="

foreach f [list $NETLIST $DEF_FILE $SDC_FILE $SPEF_FILE $QRC_TECH] {
    if {![file exists $f]} {
        error "ERROR: Required input file not found: $f"
    }
}

# ------------------------------------------------------------------------------
# Helper: Extract exact Metal10/Metal11 core ring corner coordinates from DEF
# SPECIALNETS so 100% of voltage sources (power pads) land dead-center on real
# Metal11 ring intersections (M11_M10_1 corner vias).
# ------------------------------------------------------------------------------
proc generate_pp_from_def {def_file vdd_pp vss_pp} {
    set dbu 2000.0
    set in_sn 0
    set cur_net ""
    array set ring_x {}
    array set ring_y {}
    set ring_x(VDD) {}
    set ring_y(VDD) {}
    set ring_x(VSS) {}
    set ring_y(VSS) {}

    set fp [open $def_file r]
    while {[gets $fp line] >= 0} {
        set s [string trim $line]
        if {[regexp {^UNITS[ \t]+DISTANCE[ \t]+MICRONS[ \t]+([0-9]+)} $s -> val]} {
            set dbu [expr {double($val)}]
        }
        if {[string match "SPECIALNETS*" $s]} {
            set in_sn 1
            continue
        }
        if {$in_sn} {
            if {[string match "END SPECIALNETS*" $s]} {
                break
            }
            if {[regexp {^-[ \t]+(VDD|VSS)([ \t]|$)} $s -> n]} {
                set cur_net $n
                continue
            }
            if {$cur_net eq "VDD" || $cur_net eq "VSS"} {
                # Vertical Metal10 core ring wires give exact x_left / x_right
                if {[regexp {Metal10[ \t]+([1-9][0-9]*)[ \t]+\+[ \t]+SHAPE[ \t]+RING[ \t]+\([ \t]*(-?[0-9]+)[ \t]+(-?[0-9]+)[ \t]*\)} $s -> w x y]} {
                    lappend ring_x($cur_net) [expr {$x / $dbu}]
                }
                # Horizontal Metal11 core ring wires give exact y_bot / y_top
                if {[regexp {Metal11[ \t]+([1-9][0-9]*)[ \t]+\+[ \t]+SHAPE[ \t]+RING[ \t]+\([ \t]*(-?[0-9]+)[ \t]+(-?[0-9]+)[ \t]*\)} $s -> w x y]} {
                    lappend ring_y($cur_net) [expr {$y / $dbu}]
                }
            }
        }
    }
    close $fp

    foreach {net pp_file} [list VDD $vdd_pp VSS $vss_pp] {
        set xs [lsort -real -unique $ring_x($net)]
        set ys [lsort -real -unique $ring_y($net)]
        if {[llength $xs] < 2 || [llength $ys] < 2} {
            error "ERROR: Failed to extract Metal10/Metal11 RING bounds for $net from $def_file (xs=$xs ys=$ys)"
        }
        set x_min [format "%.3f" [lindex $xs 0]]
        set x_max [format "%.3f" [lindex $xs end]]
        set y_min [format "%.3f" [lindex $ys 0]]
        set y_max [format "%.3f" [lindex $ys end]]

        set out [open $pp_file w]
        puts $out "*vsrc_name x y layer"
        puts $out "${net}_SW $x_min $y_min Metal11"
        puts $out "${net}_SE $x_max $y_min Metal11"
        puts $out "${net}_NW $x_min $y_max Metal11"
        puts $out "${net}_NE $x_max $y_max Metal11"
        close $out
        puts ">>> Generated $pp_file: X=\[$x_min, $x_max\], Y=\[$y_min, $y_max\] on Metal11"
    }
}

# ------------------------------------------------------------------------------
# 1. Load Technology, Liberty, LEF, Netlist, DEF, SDC, SPEF
# ------------------------------------------------------------------------------
read_lib [list \
    $PDK/lib/slow_vdd1v0_basiccells.lib \
    $PDK/lib/sram_2k_macro.lib \
]

read_lib -lef [list \
    $PDK/lef/gsclib045_tech.lef \
    $PDK/lef/gsclib045_macro.lef \
    $PDK/lef/sram_2k_macro.lef \
]

read_verilog $NETLIST
set_top_module $DESIGN
read_def $DEF_FILE
read_sdc $SDC_FILE
catch { set_propagated_clock [all_clocks] }
read_spef $SPEF_FILE

# ------------------------------------------------------------------------------
# 2. Generate Techonly PGV Library (and Macro PGV if needed)
# ------------------------------------------------------------------------------
set tech_cl "$PGV_DIR/techonly.cl"
if {![file exists $tech_cl]} {
    puts ">>> Generating techonly PGV library in $PGV_DIR ..."
    set_pg_library_mode -celltype techonly \
        -extraction_tech_file $QRC_TECH \
        -power_pins [list VDD $VDD_VOLT] \
        -ground_pins {VSS} \
        -filler_cells {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1}
    generate_pg_library -output $PGV_DIR
} else {
    puts ">>> Reusing existing PGV library: $tech_cl"
}

set pgv_list [glob -nocomplain $PGV_DIR/*.cl]
if {[llength $pgv_list] == 0} {
    error "ERROR: No .cl PGV library found in $PGV_DIR"
}
puts ">>> PGV libraries: $pgv_list"

# ------------------------------------------------------------------------------
# 3. Configure PG Nets, Rail Domain, and Exact Power Pads from DEF
# ------------------------------------------------------------------------------
set_pg_nets -net VDD -voltage $VDD_VOLT -threshold $VDD_THRESH
set_pg_nets -net VSS -voltage 0.0 -threshold $VSS_THRESH
set_rail_analysis_domain -name CORE -pwrnets VDD -gndnets VSS -threshold $DROP_LIMIT

set vdd_pp "$OUT_DIR/VDD.pp"
set vss_pp "$OUT_DIR/VSS.pp"
generate_pp_from_def $DEF_FILE $vdd_pp $vss_pp

# ------------------------------------------------------------------------------
# 4. Static Power Analysis (Vectorless alpha=0.20 matching Innovus signoff)
# ------------------------------------------------------------------------------
puts ">>> Running Static Power Analysis (activity=$ACTIVITY) ..."
set_power_analysis_mode -reset
set_power_analysis_mode -method static -write_static_currents true
set_power_output_dir $OUT_DIR
set_default_switching_activity -input_activity $ACTIVITY -seq_activity $ACTIVITY
report_power -outfile $OUT_DIR/power.rpt

# ------------------------------------------------------------------------------
# 5. Static Rail / IR-Drop & RLRP Analysis (HD accuracy)
# ------------------------------------------------------------------------------
puts ">>> Running Static Rail Analysis (-accuracy hd, RLRP enabled) ..."
set_rail_analysis_mode -method static -accuracy hd \
    -power_grid_library $pgv_list \
    -extraction_tech_file $QRC_TECH \
    -enable_rlrp_analysis true \
    -report_voltage_drop true

set_power_pads -reset
set_power_pads -net VDD -format xy -file $vdd_pp
set_power_pads -net VSS -format xy -file $vss_pp

set ptiavg_files [lsort -unique [concat \
    [glob -nocomplain $OUT_DIR/*.ptiavg] \
    [glob -nocomplain $OUT_DIR/pwr/*.ptiavg]]]
if {[llength $ptiavg_files] == 0} {
    error "ERROR: No .ptiavg current files found in $OUT_DIR or $OUT_DIR/pwr"
}
puts ">>> Static current files: $ptiavg_files"

set_power_data -reset
set_power_data -format current $ptiavg_files

analyze_rail -type domain -output $OUT_DIR/rail CORE

puts "=============================================================="
puts ">>> VOLTUS STATIC IR-DROP COMPLETE ($TAG)"
puts ">>> Power report : $OUT_DIR/power.rpt"
puts ">>> Rail outputs : $OUT_DIR/rail"
puts "=============================================================="
exit
