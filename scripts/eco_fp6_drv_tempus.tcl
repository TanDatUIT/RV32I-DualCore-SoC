# ==============================================================================
# eco_fp6_drv_tempus.tcl - Targeted Slew/Timing ECO on FP6_icg_u65 -> FP6_icg_eco2
# Project : Chuyen de VM1 - Physical Design Final Project (Cadence GPDK 45nm)
# Goals   :
#   1) Restore work_pnr/area_sweep/FP6_icg_u65/DBS/signoff_eco.enc.dat (read-only)
#      and write ALL outputs strictly to new tag FP6_icg_eco2.
#   2) Clean asymmetric port-level source clock latency so Innovus and Tempus
#      evaluate identical, physically symmetric clock launch/capture latency.
#   3) Eliminate all 42 max_transition > 0.280 ns violations via optDesign +
#      targeted Tcl ECO loop (upsizing weak XL/X1/X2/X4 drivers + BUFX4 repeaters).
#   4) Achieve positive Setup & Hold slack with 0 DRC / 0 Antenna / 0 Connectivity.
#   5) Export per-view post-CTS SDCs for Tempus 23.14 2-View MMMC synchronization.
# ==============================================================================

set DESIGN     soc_top
set SCRIPT_DIR [file dirname [file normalize [info script]]]
set SOC_ROOT   [file normalize [file join $SCRIPT_DIR ..]]

set SRC_TAG    [expr {[info exists ::env(SOC_SRC_TAG)] && $::env(SOC_SRC_TAG) ne "" ? $::env(SOC_SRC_TAG) : "FP6_icg_u65"}]
set RUN_TAG    [expr {[info exists ::env(SOC_RUN_TAG)] && $::env(SOC_RUN_TAG) ne "" ? $::env(SOC_RUN_TAG) : "FP6_icg_eco2"}]

set SRC_DBS    $SOC_ROOT/work_pnr/area_sweep/$SRC_TAG/DBS/signoff_eco.enc.dat
set WORK       $SOC_ROOT/work_pnr/area_sweep/$RUN_TAG
set DBS        $WORK/DBS
set OUT_DIR    $SOC_ROOT/outputs/area_sweep/$RUN_TAG
set RPT_ROOT   $SOC_ROOT/reports/pnr/area_sweep/$RUN_TAG

if {[info exists ::env(PDK)]} {
    set PDK_ROOT $::env(PDK)
} elseif {[info exists ::env(PDK_ROOT)]} {
    set PDK_ROOT $::env(PDK_ROOT)
} else {
    set PDK_ROOT [file join $::env(HOME) PDK_GPDK45]
}
set ::env(PDK)      $PDK_ROOT
set ::env(PDK_ROOT) $PDK_ROOT
set ::env(SOC_ROOT) $SOC_ROOT

foreach d [list $WORK $DBS $OUT_DIR $RPT_ROOT/route $RPT_ROOT/signoff] {
    file mkdir $d
}

setMultiCpuUsage -localCpu 1

puts "=============================================================="
puts ">>> (ECO2) Source DB : $SRC_DBS"
puts ">>> (ECO2) Output Tag: $RUN_TAG"
puts ">>> (ECO2) OUT_DIR   : $OUT_DIR"
puts ">>> (ECO2) RPT_ROOT  : $RPT_ROOT"
puts "=============================================================="

restoreDesign $SRC_DBS $DESIGN

# ------------------------------------------------------------------------------
# 1. Remove physical fillers (cover both FILL and FILLER prefixes)
# ------------------------------------------------------------------------------
puts ">>> (ECO2) Deleting existing physical fillers..."
catch { deleteFiller -prefix FILL }
catch { deleteFiller -prefix FILLER }

# ------------------------------------------------------------------------------
# 2. Configure post-route RC extraction, SI-aware AAE, and OCV+CPPR analysis
# ------------------------------------------------------------------------------
setExtractRCMode -engine postRoute -effortLevel low
if {[catch { setDelayCalMode -engine aae -SIAware true } err]} {
    puts "WARN: SI-aware AAE unavailable ($err), falling back to non-SI AAE"
    catch { setDelayCalMode -engine aae -SIAware false }
}
setAnalysisMode -analysisType onChipVariation -cppr both

# ------------------------------------------------------------------------------
# 3. Clean asymmetric port-level source clock latency so Innovus & Tempus match
#    100% physically (both launch & capture use symmetric 0.50 ns source latency)
# ------------------------------------------------------------------------------
puts ">>> (ECO2) Synchronizing symmetric source clock latency (0.50 ns) across views..."
set clean_lat "$WORK/clean_latency.sdc"
set lf [open $clean_lat w]
puts $lf "set_clock_latency -source -early -min 0.50 \[get_clocks {clk}\]"
puts $lf "set_clock_latency -source -early -max 0.50 \[get_clocks {clk}\]"
puts $lf "set_clock_latency -source -late  -min 0.50 \[get_clocks {clk}\]"
puts $lf "set_clock_latency -source -late  -max 0.50 \[get_clocks {clk}\]"
close $lf

if {[catch { update_analysis_view -name view_setup -latency_file $clean_lat } err]} {
    puts "WARN: update_analysis_view view_setup latency_file: $err"
}
if {[catch { update_analysis_view -name view_hold -latency_file $clean_lat } err]} {
    puts "WARN: update_analysis_view view_hold latency_file: $err"
}

set_interactive_constraint_modes [all_constraint_modes -active]
catch { reset_clock_latency -source [get_ports i_clk] }
catch { reset_clock_latency [get_ports i_clk] }
set_clock_latency -source 0.50 [get_clocks clk]
set_propagated_clock [all_clocks]
set_interactive_constraint_modes {}

# ------------------------------------------------------------------------------
# 4. Post-Route Optimization with temporary Setup/Hold/Slew guardband
# ------------------------------------------------------------------------------
puts ">>> (ECO2) Configuring setOptMode & temporary guardband margins..."
setOptMode -fixDRC true -fixFanoutLoad true -effort high
catch { setOptMode -maxDensity 0.92 }
catch { setOptMode -allEndPoints true }
catch { setOptMode -fixHoldAllowSetupTnsDegradation false }
catch { setOptMode -reclaimArea false }

set_interactive_constraint_modes [all_constraint_modes -active]
set_clock_uncertainty -setup 0.17 [get_clocks clk]
set_clock_uncertainty -hold  0.065 [get_clocks clk]
set_max_transition 0.265 [current_design]
set_interactive_constraint_modes {}

puts ">>> (ECO2) Running optDesign -postRoute -drv / -setup / -hold..."
optDesign -postRoute -drv   -outDir $RPT_ROOT/signoff -prefix eco2_drv
optDesign -postRoute -setup -outDir $RPT_ROOT/signoff -prefix eco2_setup
optDesign -postRoute -hold  -outDir $RPT_ROOT/signoff -prefix eco2_hold

# ------------------------------------------------------------------------------
# 5. Targeted Tcl ECO loop for any remaining max_transition > 0.270 ns
# ------------------------------------------------------------------------------
proc find_upsize_cell {cell_name actual_slew} {
    if {![regexp {^(.*)(XL|X1|X2|X3|X4|X6|X8|X12|X16)$} $cell_name _ base drv]} {
        return ""
    }
    switch -- $drv {
        "XL"  { set cands [expr {$actual_slew > 0.34 ? [list X4 X2 X1] : [list X2 X4 X1]}] }
        "X1"  { set cands [expr {$actual_slew > 0.34 ? [list X4 X2]    : [list X2 X4]}] }
        "X2"  { set cands [list X6 X4 X8] }
        "X3"  { set cands [list X6 X4 X8] }
        "X4"  { set cands [list X8 X6] }
        "X6"  { set cands [list X8] }
        "X8"  { set cands [list X12] }
        "X12" { set cands [list X16] }
        default { set cands [list] }
    }
    foreach c $cands {
        set cand_cell "${base}${c}"
        set exists ""
        catch { set exists [dbGet -e head.libCells.name $cand_cell] }
        if {$exists ne "" && $exists ne "0x0"} {
            return $cand_cell
        }
    }
    return ""
}

proc fix_max_tran_eco {work_dir max_iters target_slew} {
    set_interactive_constraint_modes [all_constraint_modes -active]
    set_max_transition $target_slew [current_design]
    set_interactive_constraint_modes {}

    for {set iter 1} {$iter <= $max_iters} {incr iter} {
        extractRC
        set rpt_file "$work_dir/max_tran_iter${iter}.rpt"
        report_constraint -drv_violation_type max_transition -all_violators > $rpt_file

        array unset net_worst
        array unset net_pin
        array set net_worst {}
        array set net_pin {}

        set fh [open $rpt_file r]
        while {[gets $fh line] >= 0} {
            if {[regexp {^\s*\|\s*(\S+)\s*\|\s*([0-9.]+)\s*\|\s*([0-9.]+)\s*\|\s*([-0-9.]+)\s*\|\s*(\S+)\s*\|} \
                    $line _ pin_name req_slew act_slew slk view_name]} {
                if {$pin_name eq "Pin"} { continue }
                set term_ptr ""
                catch { set term_ptr [dbGet -e -p top.insts.instTerms.name $pin_name] }
                if {$term_ptr eq "" || $term_ptr eq "0x0"} { continue }
                set net_ptr ""
                catch { set net_ptr [dbGet -e $term_ptr.net] }
                if {$net_ptr eq "" || $net_ptr eq "0x0"} { continue }
                set is_clk 0
                catch { set is_clk [dbGet $net_ptr.isClock] }
                if {$is_clk == 1} { continue }
                set net_name [dbGet $net_ptr.name]
                if {![info exists net_worst($net_name)] || $act_slew > $net_worst($net_name)} {
                    set net_worst($net_name) $act_slew
                    set net_pin($net_name) $pin_name
                }
            }
        }
        close $fh

        set n_viol [array size net_worst]
        puts ">>> (ECO2-SLEW) Iter $iter: found $n_viol violating nets (threshold=$target_slew ns)"
        if {$n_viol == 0} {
            break
        }

        set n_upsized 0
        set n_buffered 0
        catch {
            setEcoMode -reset
            setEcoMode -batchMode true -updateTiming false -refinePlace false \
                -honorDontUse true -honorDontTouch true -honorFixedStatus true
        }
        foreach net_name [array names net_worst] {
            set act_slew $net_worst($net_name)
            set net_ptr [dbGet -e -p top.nets.name $net_name]
            if {$net_ptr eq "" || $net_ptr eq "0x0"} { continue }

            set drv_terms ""
            catch { set drv_terms [dbGet -e -p $net_ptr.instTerms.isOutput 1] }
            if {$drv_terms eq "" || $drv_terms eq "0x0"} { continue }
            set drv_term [lindex $drv_terms 0]
            set drv_inst_ptr [dbGet $drv_term.inst]
            set drv_inst [dbGet $drv_inst_ptr.name]
            set drv_cell [dbGet $drv_inst_ptr.cell.name]
            set drv_pin  [dbGet $drv_term.name]

            # Never touch SRAM macros or ICG clock-gating cells
            if {[string match "*sram*" $drv_cell] || [string match "TLAT*" $drv_cell]} {
                continue
            }

            set next_cell [find_upsize_cell $drv_cell $act_slew]
            if {$next_cell ne ""} {
                if {![catch { ecoChangeCell -inst $drv_inst -cell $next_cell } err]} {
                    puts "    \[UPSIZE\] $drv_inst ($drv_cell -> $next_cell) net=$net_name slew=$act_slew"
                    incr n_upsized
                } else {
                    puts "    \[WARN\] ecoChangeCell failed on $drv_inst -> $next_cell: $err"
                }
            } else {
                # Driver already at max drive strength -> insert BUFX4 near driver
                if {![catch { ecoAddRepeater -net $net_name -cell BUFX4 -relativeDistToSink 0.85 } err]} {
                    puts "    \[BUFFER\] net=$net_name drv=$drv_inst ($drv_cell) slew=$act_slew -> BUFX4 @0.85"
                    incr n_buffered
                } elseif {![catch { ecoAddRepeater -term $drv_pin -cell BUFX4 } err2]} {
                    puts "    \[BUFFER-TERM\] term=$drv_pin ($drv_cell) slew=$act_slew -> BUFX4"
                    incr n_buffered
                } else {
                    puts "    \[WARN\] ecoAddRepeater failed on $net_name: $err / $err2"
                }
            }
        }
        catch { setEcoMode -batchMode false }

        puts ">>> (ECO2-SLEW) Iter $iter applied: upsized=$n_upsized, buffered=$n_buffered"
        if {$n_upsized == 0 && $n_buffered == 0} {
            break
        }
        ecoPlace -useSpareCells false
        ecoRoute
        ecoRoute -fix_drc
    }
}

puts ">>> (ECO2) Starting Targeted Tcl Slew ECO loop..."
fix_max_tran_eco $WORK 4 0.272

# Re-close Setup/Hold cleanly after slew ECO edits (keep guardband active)
puts ">>> (ECO2) Incremental Post-Route Setup & Hold closure after Slew ECO..."
optDesign -postRoute -setup -incremental -outDir $RPT_ROOT/signoff -prefix eco2_post_slew_setup
optDesign -postRoute -hold  -incremental -outDir $RPT_ROOT/signoff -prefix eco2_post_slew_hold

# Final targeted slew polish in case hold fixing added weak cells
puts ">>> (ECO2) Final Slew Polish pass..."
fix_max_tran_eco $WORK 2 0.275

# ------------------------------------------------------------------------------
# 6. Restore exact golden SDC margins (0.15 setup, 0.05 hold, 0.28 max_tran)
# ------------------------------------------------------------------------------
puts ">>> (ECO2) Restoring nominal SDC margins (setup_unc=0.15, hold_unc=0.05, max_tran=0.28)..."
set_interactive_constraint_modes [all_constraint_modes -active]
set_clock_uncertainty -setup 0.15 [get_clocks clk]
set_clock_uncertainty -hold  0.05 [get_clocks clk]
set_max_transition 0.28 [current_design]
set_interactive_constraint_modes {}

# ------------------------------------------------------------------------------
# 7. Final NanoRoute polish, filler-free netlist, fillers, physical sign-off
# ------------------------------------------------------------------------------
setNanoRouteMode -droutePostRouteSwapVia multiCut
setNanoRouteMode -drouteFixAntenna true
ecoRoute
ecoRoute -fix_drc

# Save filler-free netlist for LEC, Tempus, and GLS BEFORE re-adding fillers
saveNetlist $OUT_DIR/${DESIGN}_pnr_lec.v

puts ">>> (ECO2) Re-adding physical fillers (FILL64..FILL1) with -doDRC true..."
addFiller -cell {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1} -prefix FILL -doDRC true
ecoRoute
ecoRoute -fix_drc

puts ">>> (ECO2) Physical Sign-off Verification (DRC / Antenna / Connectivity)..."
verify_drc -limit 1000 -report $RPT_ROOT/route/drc_fixed.rpt
verifyProcessAntenna -report $RPT_ROOT/route/antenna.rpt
verifyConnectivity -type all -error 1000 -warning 50 -report $RPT_ROOT/route/connectivity.rpt

# If any residual DRC remained after filler insertion, run one more repair pass
set drc_fh [open $RPT_ROOT/route/drc_fixed.rpt r]
set drc_txt [read $drc_fh]
close $drc_fh
if {![string match "*No DRC violations were found*" $drc_txt]} {
    puts ">>> (ECO2) Residual DRC detected -> running second ecoRoute + ecoRoute -fix_drc pass..."
    ecoRoute
    ecoRoute -fix_drc
    verify_drc -limit 1000 -report $RPT_ROOT/route/drc_fixed.rpt
    verifyProcessAntenna -report $RPT_ROOT/route/antenna.rpt
    verifyConnectivity -type all -error 1000 -warning 50 -report $RPT_ROOT/route/connectivity.rpt
}

# ------------------------------------------------------------------------------
# 8. Final RC Extraction, SPEF, 2-Corner Sign-off STA, Power, Summary, Post-CTS SDC
# ------------------------------------------------------------------------------
puts ">>> (ECO2) Final RC Extraction & SPEF export..."
extractRC
rcOut -spef $OUT_DIR/$DESIGN.spef

puts ">>> (ECO2) Running Final Sign-off Setup & Hold STA..."
timeDesign -postRoute -pathReports -drvReports -slackReports -numPaths 50 \
    -prefix signoff_setup -outDir $RPT_ROOT/signoff
timeDesign -postRoute -hold -pathReports -slackReports -numPaths 50 \
    -prefix signoff_hold  -outDir $RPT_ROOT/signoff

summaryReport -noHtml -outfile $RPT_ROOT/signoff/design_summary.rpt
reportDensity > $RPT_ROOT/signoff/density.rpt
report_power  -outfile $RPT_ROOT/signoff/power.rpt
report_constraint -all_violators > $RPT_ROOT/signoff/constraint_violators.rpt

puts ">>> (ECO2) Exporting per-view Post-CTS SDCs for Tempus 23.14..."
write_sdc -view view_setup $OUT_DIR/soc_postcts_setup.sdc
write_sdc -view view_hold  $OUT_DIR/soc_postcts_hold.sdc

# ------------------------------------------------------------------------------
# 9. Export physical netlist, DEF, SDF, GDSII, and Innovus DB
# ------------------------------------------------------------------------------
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

saveDesign $DBS/signoff_eco2.enc

puts "=============================================================="
puts ">>> ECO2 GOLDEN SIGNOFF DONE ($RUN_TAG)"
puts ">>> Netlist (LEC)  : $OUT_DIR/${DESIGN}_pnr_lec.v"
puts ">>> SPEF           : $OUT_DIR/$DESIGN.spef"
puts ">>> SDC Setup/Hold : $OUT_DIR/soc_postcts_setup.sdc / soc_postcts_hold.sdc"
puts ">>> Reports        : $RPT_ROOT"
puts "=============================================================="
exit
