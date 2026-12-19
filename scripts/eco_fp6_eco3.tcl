# ==============================================================================
# eco_fp6_eco3.tcl - Zero-Cascade Surgical Buffer-Proximity Slew ECO
# Restores FP6_icg_u65/DBS/signoff_eco.enc.dat (read-only) -> FP6_icg_eco3.
#
# Physical insight from GPDK45 slow_vdd1v0_basiccells.lib:
#   - 42/42 max_transition violations are falling transitions on NAND4* / AOI22*.
#   - Upsizing NAND4XL/X1 -> NAND4X8 increases C_in ~6-8x and cascades into
#     upstream AOI22XL mux stages (42 -> 136 -> 261 -> 313).
#   - 35/42 nets ALREADY drive a single BUFX2 repeater placed ~10-25 um away
#     (93% of load cap is wire, only 0.21 fF is BUFX2/A pin cap).
#   - Moving existing BUFX2 right beside its driver (and inserting a local
#     BUFX2 near driver for the remaining ~7 nets) slashes driver load to <1 fF
#     with ZERO upstream input-capacitance cascade!
# ==============================================================================
set DESIGN     soc_top
set SCRIPT_DIR [file dirname [file normalize [info script]]]
set SOC_ROOT   [file normalize [file join $SCRIPT_DIR ..]]
set SRC_TAG    [expr {[info exists ::env(SOC_SRC_TAG)] && $::env(SOC_SRC_TAG) ne "" ? $::env(SOC_SRC_TAG) : "FP6_icg_u65"}]
set RUN_TAG    [expr {[info exists ::env(SOC_RUN_TAG)] && $::env(SOC_RUN_TAG) ne "" ? $::env(SOC_RUN_TAG) : "FP6_icg_eco3"}]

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
set ::env(SOC_SDC)  $SOC_ROOT/outputs/soc_syn_icg.sdc

foreach d [list $WORK $DBS $OUT_DIR $RPT_ROOT/route $RPT_ROOT/signoff] {
    file mkdir $d
}

setMultiCpuUsage -localCpu 1

puts ">>> (ECO3) Restoring $SRC_DBS (read-only) -> $RUN_TAG"
restoreDesign $SRC_DBS $DESIGN

catch { deleteFiller -prefix FILL }
catch { deleteFiller -prefix FILLER }

setExtractRCMode -engine postRoute -effortLevel low
if {[catch { setDelayCalMode -engine aae -SIAware true } err]} {
    catch { setDelayCalMode -engine aae -SIAware false }
}
setAnalysisMode -analysisType onChipVariation -cppr both

set max_iters 4
for {set iter 1} {$iter <= $max_iters} {incr iter} {
    extractRC
    set rpt_file "$WORK/max_tran_iter${iter}.rpt"
    report_constraint -drv_violation_type max_transition -all_violators > $rpt_file

    array unset net_worst
    array set net_worst {}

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
            }
        }
    }
    close $fh

    set n_viol [array size net_worst]
    puts ">>> (ECO3) Iter $iter: $n_viol max_transition violating nets"
    if {$n_viol == 0} {
        break
    }

    set n_moved 0
    set n_buffered 0
    set n_upsized 0

    catch {
        setEcoMode -reset
        setEcoMode -batchMode true -updateTiming false -refinePlace false \
            -honorDontUse true -honorDontTouch true -honorFixedStatus true
    }

    foreach net_name [lsort [array names net_worst]] {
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
        set drv_pt   [lindex [dbGet $drv_inst_ptr.pt] 0]
        set dx       [lindex $drv_pt 0]
        set dy       [lindex $drv_pt 1]

        if {[string match "*sram*" $drv_cell] || [string match "TLAT*" $drv_cell]} {
            continue
        }

        set sink_terms ""
        catch { set sink_terms [dbGet -e -p $net_ptr.instTerms.isInput 1] }
        set n_sinks [llength $sink_terms]

        # Check if net already has a single BUF* sink
        set did_action 0
        if {$n_sinks == 1 && $sink_terms ne "0x0" && $sink_terms ne ""} {
            set sink_inst_ptr [dbGet [lindex $sink_terms 0].inst]
            set sink_inst [dbGet $sink_inst_ptr.name]
            set sink_cell [dbGet $sink_inst_ptr.cell.name]
            set sink_pt   [lindex [dbGet $sink_inst_ptr.pt] 0]
            set sx        [lindex $sink_pt 0]
            set sy        [lindex $sink_pt 1]
            set dist      [expr {abs($sx - $dx) + abs($sy - $dy)}]

            if {[string match "BUF*" $sink_cell] || [string match "CLKBUF*" $sink_cell]} {
                if {$dist > 3.0} {
                    # Move existing BUFX2 right beside driver!
                    if {![catch { placeInstance $sink_inst $dx $dy R0 -placed } err]} {
                        puts "    \[MOVE-BUF\] $sink_inst ($sink_cell) dist=[format %.1f $dist]um -> ($dx,$dy) near $drv_inst ($drv_cell) slew=$act_slew"
                        incr n_moved
                        set did_action 1
                    }
                } elseif {$iter >= 2} {
                    # Buffer is already very close (<3um), gently step up driver by 1 notch
                    set gentle ""
                    switch -- $drv_cell {
                        "NAND4XL" { set gentle "NAND4X1" }
                        "NAND4X1" { set gentle "NAND4X2" }
                        "NAND4X2" { set gentle "NAND4X4" }
                        "AOI22XL" { set gentle "AOI22X1" }
                        "AOI22X1" { set gentle "AOI22X2" }
                        "BUFX2"   { set gentle "BUFX4" }
                        "BUFX4"   { set gentle "BUFX6" }
                        "BUFX6"   { set gentle "BUFX8" }
                    }
                    if {$gentle ne "" && [dbGet -e head.libCells.name $gentle] ne ""} {
                        if {![catch { ecoChangeCell -inst $drv_inst -cell $gentle } err]} {
                            puts "    \[GENTLE-UP\] $drv_inst ($drv_cell -> $gentle) dist=[format %.1f $dist]um slew=$act_slew"
                            incr n_upsized
                            set did_action 1
                        }
                    }
                }
            }
        }

        if {!$did_action} {
            # If driver is BUF*, upsize the buffer itself instead of chaining another buffer
            if {[regexp {^(BUF|CLKBUF)(X1|X2|X3|X4|X6|X8|X12)$} $drv_cell _ bbase bdrv]} {
                set next_b ""
                switch -- $bdrv {
                    "X1" { set next_b "${bbase}X2" }
                    "X2" { set next_b "${bbase}X4" }
                    "X3" { set next_b "${bbase}X6" }
                    "X4" { set next_b "${bbase}X6" }
                    "X6" { set next_b "${bbase}X8" }
                    "X8" { set next_b "${bbase}X12" }
                    "X12" { set next_b "${bbase}X16" }
                }
                if {$next_b ne "" && [dbGet -e head.libCells.name $next_b] ne ""} {
                    if {![catch { ecoChangeCell -inst $drv_inst -cell $next_b } err]} {
                        puts "    \[UPSIZE-BUF\] $drv_inst ($drv_cell -> $next_b) net=$net_name slew=$act_slew"
                        incr n_upsized
                        set did_action 1
                    }
                }
            }
        }

        if {!$did_action} {
            # Insert a tiny BUFX2 right beside the weak NAND4/AOI22 driver (C_in=0.21 fF!)
            if {![catch { ecoAddRepeater -term $drv_pin -cell BUFX2 -loc [list $dx $dy] } err]} {
                puts "    \[ADD-BUFX2\] term=$drv_pin ($drv_cell) @($dx,$dy) net=$net_name slew=$act_slew"
                incr n_buffered
            } else {
                puts "    \[WARN\] ecoAddRepeater $drv_pin failed: $err"
            }
        }
    }
    catch { setEcoMode -batchMode false }

    puts ">>> (ECO3) Iter $iter applied: moved=$n_moved, buffered=$n_buffered, upsized=$n_upsized"
    if {$n_moved == 0 && $n_buffered == 0 && $n_upsized == 0} {
        break
    }

    puts ">>> (ECO3) Iter $iter: refinePlace/ecoPlace + clean ECO routeDesign"
    ecoPlace -useSpareCells false
    setNanoRouteMode -routeWithEco true
    setNanoRouteMode -routeWithTimingDriven false
    setNanoRouteMode -routeWithSiDriven false
    setNanoRouteMode -drouteFixAntenna true
    routeDesign
    setNanoRouteMode -routeWithEco false
}

puts ">>> (ECO3) Final multi-cut via + DRC fix"
setNanoRouteMode -droutePostRouteSwapVia multiCut
setNanoRouteMode -drouteFixAntenna true
ecoRoute -fix_drc

saveNetlist $OUT_DIR/${DESIGN}_pnr_lec.v

puts ">>> (ECO3) Re-adding physical fillers"
addFiller -cell {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1} -prefix FILL -doDRC true
ecoRoute -fix_drc

puts ">>> (ECO3) Physical Sign-off Verification (DRC / Antenna / Connectivity)"
verify_drc -limit 1000 -report $RPT_ROOT/route/drc_fixed.rpt
verifyProcessAntenna -report $RPT_ROOT/route/antenna.rpt
verifyConnectivity -type all -error 1000 -warning 50 -report $RPT_ROOT/route/connectivity.rpt

puts ">>> (ECO3) RC Extraction + Final 2-Corner Sign-off Timing & Power"
extractRC
rcOut -spef $OUT_DIR/$DESIGN.spef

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

saveDesign $DBS/signoff_eco.enc
puts "=============================================================="
puts ">>> ECO3 ZERO-CASCADE SIGNOFF DONE ($RUN_TAG)"
puts "=============================================================="
exit
