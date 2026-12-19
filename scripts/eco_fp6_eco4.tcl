# ==============================================================================
# eco_fp6_eco4.tcl - Filler-Slot + 1D Same-Row Coalescing Surgical Slew ECO
# Restores FP6_icg_u65/DBS/signoff_eco.enc.dat (read-only) -> FP6_icg_eco4.
#
# Physical & Placement Strategy (fixes ECO3 ecoPlace ejection):
#   1. Keep all 20,430 FILL* cells intact at restore (do NOT deleteFiller first).
#   2. Build an exact DBU-grid CoreSite row map (stdcells, macros, pBlkgs, fillers).
#   3. For each max_transition violating net (sorted worst-slew first):
#      - Find the closest legal (fx, fy, orient) slot of width = buf_width:
#        (a) First check existing contiguous filler/empty spans (0 neighbor shifts).
#        (b) In dense 95-100% RegFile hotspots where fillers are fragmented into
#            FILL1/2/4, coalesce fragmented fillers along the SAME row (dy or
#            dy +/- 1..3 rows) by sliding a few movable neighbors horizontally by
#            <= 1.0 um (never moving FIXED/macros/TLAT*/CLK*/drivers/ECO bufs).
#      - Delete ONLY the overlapping FILL* instances, apply exact placeInstance
#        (or ecoAddRepeater + placeInstance) — NEVER call ecoPlace!
#   4. Verify checkPlace reports 0 overlaps, then run ECO-only NanoRoute.
#   5. Optional Iter 2/3 cleanup (including coalesced-width 1-step gentle upsize
#      ONLY if buffer is already <= 2.0 um away and upstream input slew < 0.18 ns).
#   6. Full clean sign-off: multiCut + ecoRoute -fix_drc -> deleteFiller ->
#      saveNetlist (LEC) -> addFiller -doDRC true -> ecoRoute -fix_drc ->
#      verify_drc/antenna/connectivity -> extractRC/SPEF -> 2-corner timing ->
#      summary/density/power/violators/post-CTS SDCs/DEF/SDF/GDS/saveDesign.
# ==============================================================================
set DESIGN     soc_top
set SCRIPT_DIR [file dirname [file normalize [info script]]]
set SOC_ROOT   [file normalize [file join $SCRIPT_DIR ..]]
set SRC_TAG    [expr {[info exists ::env(SOC_SRC_TAG)] && $::env(SOC_SRC_TAG) ne "" ? $::env(SOC_SRC_TAG) : "FP6_icg_u65"}]
set RUN_TAG    [expr {[info exists ::env(SOC_RUN_TAG)] && $::env(SOC_RUN_TAG) ne "" ? $::env(SOC_RUN_TAG) : "FP6_icg_eco4"}]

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

puts ">>> (ECO4) Restoring $SRC_DBS (read-only, keeping all FILL* intact) -> $RUN_TAG"
restoreDesign $SRC_DBS $DESIGN

setExtractRCMode -engine postRoute -effortLevel low
if {[catch { setDelayCalMode -engine aae -SIAware true } err]} {
    catch { setDelayCalMode -engine aae -SIAware false }
}
setAnalysisMode -analysisType onChipVariation -cppr both

# ------------------------------------------------------------------------------
# Exact DBU / Site / LibCell Geometry Queries
# ------------------------------------------------------------------------------
set ::DBU    [dbGet head.dbUnits]
set site_ptr [dbGet -p head.sites.name CoreSite]
set ::SITE_W [expr {int(round([dbGet $site_ptr.size_x] * $::DBU))}]
set ::ROW_H  [expr {int(round([dbGet $site_ptr.size_y] * $::DBU))}]

proc um2dbu {v} {
    return [expr {int(round($v * $::DBU))}]
}
proc dbu2um {v} {
    return [format "%.4f" [expr {double($v) / double($::DBU)}]]
}

set bufx2_ptr [dbGet -e -p head.libCells.name BUFX2]
set bufx3_ptr [dbGet -e -p head.libCells.name BUFX3]
set ::BUFX2_W [um2dbu [dbGet $bufx2_ptr.size_x]]
set ::BUFX3_W [expr {$bufx3_ptr ne "" && $bufx3_ptr ne "0x0" ? [um2dbu [dbGet $bufx3_ptr.size_x]] : $::BUFX2_W}]
puts [format ">>> (ECO4) Geometry: DBU=%d SITE_W=%.2fum ROW_H=%.2fum BUFX2_W=%.2fum BUFX3_W=%.2fum" \
    $::DBU [expr {double($::SITE_W)/$::DBU}] [expr {double($::ROW_H)/$::DBU}] \
    [expr {double($::BUFX2_W)/$::DBU}] [expr {double($::BUFX3_W)/$::DBU}]]

# ------------------------------------------------------------------------------
# Helper: Safely delete a single FILL* physical instance
# ------------------------------------------------------------------------------
proc remove_filler_inst {fill_name x1_dbu y1_dbu x2_dbu y2_dbu} {
    if {[dbGet -e top.insts.name $fill_name] eq ""} {
        return
    }
    catch { deleteInst $fill_name }
    if {[dbGet -e top.insts.name $fill_name] ne ""} {
        # Fallback: surgical area delete strictly inside this filler's box
        set bx1 [format "%.4f" [expr {double($x1_dbu)/$::DBU + 0.05}]]
        set by1 [format "%.4f" [expr {double($y1_dbu)/$::DBU + 0.05}]]
        set bx2 [format "%.4f" [expr {double($x2_dbu)/$::DBU - 0.05}]]
        set by2 [format "%.4f" [expr {double($y2_dbu)/$::DBU - 0.05}]]
        catch { deleteFiller -prefix FILL -area [list $bx1 $by1 $bx2 $by2] }
    }
    if {[dbGet -e top.insts.name $fill_name] ne ""} {
        puts "    \[WARN\] Could not delete filler $fill_name!"
    }
}

# ------------------------------------------------------------------------------
# Helper: Delete all FILL* instances on row $ry overlapping [u1, u2]
# ------------------------------------------------------------------------------
proc clear_fillers_in_span {ry u1 u2} {
    if {![info exists ::row_fills($ry)]} { return }
    set kept {}
    foreach f $::row_fills($ry) {
        lassign $f fx1 fx2 fname
        if {$fx1 < $u2 && $fx2 > $u1} {
            remove_filler_inst $fname $fx1 $ry $fx2 [expr {$ry + $::ROW_H}]
        } else {
            lappend kept $f
        }
    }
    set ::row_fills($ry) $kept
}

# ------------------------------------------------------------------------------
# Helper: Build exact DBU row occupancy + filler map from current Innovus DB
# ------------------------------------------------------------------------------
proc build_row_map {locked_list} {
    array unset ::row_xmin
    array unset ::row_xmax
    array unset ::row_orient
    array unset ::row_has_double
    array unset ::row_occ
    array unset ::row_fills
    array set ::row_xmin       {}
    array set ::row_xmax       {}
    array set ::row_orient     {}
    array set ::row_has_double {}
    array set ::row_occ        {}
    array set ::row_fills      {}

    array set is_locked {}
    foreach nm $locked_list {
        set is_locked($nm) 1
    }

    foreach rptr [dbGet -e top.fPlan.rows] {
        set sname [dbGet $rptr.site.name]
        set rbox  [lindex [dbGet $rptr.box] 0]
        set ry1   [um2dbu [lindex $rbox 1]]
        if {$sname eq "CoreSiteDouble"} {
            set ::row_has_double($ry1) 1
            continue
        }
        if {$sname ne "CoreSite"} { continue }
        set rx1  [um2dbu [lindex $rbox 0]]
        set rx2  [um2dbu [lindex $rbox 2]]
        set rori [dbGet $rptr.orient]
        switch -- $rori {
            "N"  { set rori "R0" }
            "S"  { set rori "R180" }
            "FS" { set rori "MX" }
            "FN" { set rori "MY" }
        }
        set ::row_xmin($ry1)   $rx1
        set ::row_xmax($ry1)   $rx2
        set ::row_orient($ry1) $rori
        set ::row_occ($ry1)    {}
        set ::row_fills($ry1)  {}
    }

    set row_ys [lsort -integer [array names ::row_xmin]]
    set n_fill 0
    set n_std  0
    set n_obs  0

    set all_boxes  [dbGet -e top.insts.box]
    set all_names  [dbGet -e top.insts.name]
    set all_cells  [dbGet -e top.insts.cell.name]
    set all_pstats [dbGet -e top.insts.pStatus]

    foreach ibox $all_boxes iname $all_names cname $all_cells pstat $all_pstats {
        set x1 [um2dbu [lindex $ibox 0]]
        set y1 [um2dbu [lindex $ibox 1]]
        set x2 [um2dbu [lindex $ibox 2]]
        set y2 [um2dbu [lindex $ibox 3]]

        if {[string match "FILL*" $cname]} {
            if {[info exists ::row_fills($y1)]} {
                lappend ::row_fills($y1) [list $x1 $x2 $iname]
                incr n_fill
            }
            continue
        }

        set h [expr {$y2 - $y1}]
        if {$h <= $::ROW_H + 100 && [info exists ::row_occ($y1)]} {
            set mov 1
            if {$pstat ne "placed"} { set mov 0 }
            if {[info exists is_locked($iname)]} { set mov 0 }
            if {[string match "*sram*" $cname] || [string match "TLAT*" $cname] || \
                [string match "CLK*" $cname] || [string match "WELLTAP*" $cname] || \
                [string match "ENDCAP*" $cname] || [string match "DECAP*" $cname] || \
                [string match "ANTENNA*" $cname]} {
                set mov 0
            }
            lappend ::row_occ($y1) [list $x1 $x2 $mov $iname $cname]
            incr n_std
        } else {
            # Multi-row macro or special block -> immovable obstacle on all overlapped rows
            foreach ry $row_ys {
                if {$ry < $y2 && ($ry + $::ROW_H) > $y1} {
                    lappend ::row_occ($ry) [list $x1 $x2 0 "__OBS__$iname" $cname]
                    incr n_obs
                }
            }
        }
    }

    # Include any hard placement blockages
    catch {
        foreach bptr [dbGet -e top.fPlan.pBlkgs] {
            set btype [dbGet $bptr.type]
            if {$btype ne "hard"} { continue }
            foreach bbox [dbGet $bptr.boxes] {
                set bx1 [um2dbu [lindex $bbox 0]]
                set by1 [um2dbu [lindex $bbox 1]]
                set bx2 [um2dbu [lindex $bbox 2]]
                set by2 [um2dbu [lindex $bbox 3]]
                foreach ry $row_ys {
                    if {$ry < $by2 && ($ry + $::ROW_H) > $by1} {
                        lappend ::row_occ($ry) [list $bx1 $bx2 0 "__PBLKG__" "PBLKG"]
                        incr n_obs
                    }
                }
            }
        }
    }

    foreach ry $row_ys {
        set ::row_occ($ry)   [lsort -integer -index 0 $::row_occ($ry)]
        set ::row_fills($ry) [lsort -integer -index 0 $::row_fills($ry)]
    }
    puts ">>> (ECO4) Row map built: [llength $row_ys] CoreSite rows ([array size ::row_has_double] CoreSiteDouble), $n_std stdcells, $n_fill fillers, $n_obs macro/blkg slices"
}

# ------------------------------------------------------------------------------
# Helper: Remove an instance by name from its row_occ entry (returns old entry)
# ------------------------------------------------------------------------------
proc row_map_remove_inst {ry inst_name} {
    if {![info exists ::row_occ($ry)]} { return "" }
    set new_list {}
    set removed ""
    foreach entry $::row_occ($ry) {
        if {[lindex $entry 3] eq $inst_name} {
            set removed $entry
        } else {
            lappend new_list $entry
        }
    }
    set ::row_occ($ry) $new_list
    return $removed
}

# ------------------------------------------------------------------------------
# Helper: Insert an occupancy entry into row_occ($ry) keeping sorted order
# ------------------------------------------------------------------------------
proc row_map_insert_entry {ry entry} {
    lappend ::row_occ($ry) $entry
    set ::row_occ($ry) [lsort -integer -index 0 $::row_occ($ry)]
}

# ------------------------------------------------------------------------------
# Helper: Search for the best legal slot of width $need_w near ($dx, $dy)
# Uses (a) direct contiguous free/filler span (0 shifts) and
#      (b) 1D same-row filler coalescing (splitting deficit L+R, max shift <= max_shift_dbu).
# Returns: {} if none found, else:
#   {score dist_um ry sx left_shifts right_shifts}
# where each shift is {idx new_x1 shift_dbu inst_name cell_name old_x1 old_x2}
# ------------------------------------------------------------------------------
proc find_best_slot {dx dy need_w max_shift_dbu max_rows max_dx_dbu {req_site "CoreSite"} {req_orient ""}} {
    set best ""
    set best_score 1e18

    set dy_lim [expr {$max_rows * $::ROW_H + 100}]
    foreach ry [lsort -integer [array names ::row_xmin]] {
        set dy_abs [expr {abs($ry - $dy)}]
        if {$dy_abs > $dy_lim} { continue }
        if {$req_site eq "CoreSiteDouble" && ![info exists ::row_has_double($ry)]} { continue }
        if {$req_orient ne "" && $::row_orient($ry) ne $req_orient} { continue }

        set xmin $::row_xmin($ry)
        set xmax $::row_xmax($ry)
        set occ  $::row_occ($ry)
        set m    [llength $occ]

        for {set k 0} {$k <= $m} {incr k} {
            set gx1 [expr {$k == 0 ? $xmin : [lindex $occ [expr {$k - 1}] 1]}]
            set gx2 [expr {$k == $m ? $xmax : [lindex $occ $k 0]}]
            if {$gx2 < $dx - $max_dx_dbu || $gx1 > $dx + $max_dx_dbu} { continue }

            set gap [expr {$gx2 - $gx1}]
            if {$gap < 0} { continue }

            # --- Case A: Direct contiguous free/filler slot (0 neighbor shifts) ---
            if {$gap >= $need_w} {
                set sx $dx
                if {$sx < $gx1} { set sx $gx1 }
                if {$sx > $gx2 - $need_w} { set sx [expr {$gx2 - $need_w}] }
                # Snap to SITE_W relative to xmin
                set steps [expr {int(round(double($sx - $xmin) / double($::SITE_W)))}]
                set sx [expr {$xmin + $steps * $::SITE_W}]
                if {$sx < $gx1} { set sx $gx1 }
                if {$sx > $gx2 - $need_w} { set sx [expr {$gx2 - $need_w}] }
                if {$sx >= $gx1 && $sx + $need_w <= $gx2} {
                    set dist_um [expr {(abs($sx - $dx) + $dy_abs) / double($::DBU)}]
                    set score $dist_um
                    if {$score < $best_score} {
                        set best_score $score
                        set best [list $score $dist_um $ry $sx {} {}]
                    }
                }
                continue
            }

            # --- Case B: 1D same-row filler coalescing (only if max_shift_dbu > 0) ---
            if {$max_shift_dbu <= 0} { continue }
            set deficit [expr {$need_w - $gap}]
            if {$deficit > 2 * $max_shift_dbu} { continue }

            set l_max [expr {$deficit < $max_shift_dbu ? $deficit : $max_shift_dbu}]
            for {set L 0} {$L <= $l_max} {incr L $::SITE_W} {
                set R [expr {$deficit - $L}]
                if {$R > $max_shift_dbu} { continue }

                set sx [expr {$gx1 - $L}]
                if {$sx < $xmin || $sx + $need_w > $xmax} { continue }

                # Early lower-bound prune on Manhattan distance alone
                set dist_um [expr {(abs($sx - $dx) + $dy_abs) / double($::DBU)}]
                if {$dist_um >= $best_score} { continue }

                # Push left by L
                set ok 1
                set lshifts {}
                set rem $L
                set i [expr {$k - 1}]
                set hops 0
                while {$rem > 0} {
                    if {$i < 0 || $hops >= 16} { set ok 0; break }
                    lassign [lindex $occ $i] cx1 cx2 cmov cname ccell
                    if {!$cmov} { set ok 0; break }
                    set new_cx1 [expr {$cx1 - $rem}]
                    if {$new_cx1 < $xmin} { set ok 0; break }
                    lappend lshifts [list $i $new_cx1 $rem $cname $ccell $cx1 $cx2]
                    set prev_x2 [expr {$i == 0 ? $xmin : [lindex $occ [expr {$i - 1}] 1]}]
                    set g_left  [expr {$cx1 - $prev_x2}]
                    if {$g_left < 0} { set ok 0; break }
                    set rem [expr {$rem > $g_left ? ($rem - $g_left) : 0}]
                    incr i -1
                    incr hops
                }
                if {!$ok} { continue }

                # Push right by R
                set rshifts {}
                set rem $R
                set j $k
                set hops 0
                while {$rem > 0} {
                    if {$j >= $m || $hops >= 16} { set ok 0; break }
                    lassign [lindex $occ $j] cx1 cx2 cmov cname ccell
                    if {!$cmov} { set ok 0; break }
                    set new_cx2 [expr {$cx2 + $rem}]
                    if {$new_cx2 > $xmax} { set ok 0; break }
                    lappend rshifts [list $j [expr {$cx1 + $rem}] $rem $cname $ccell $cx1 $cx2]
                    set next_x1 [expr {$j == $m - 1 ? $xmax : [lindex $occ [expr {$j + 1}] 0]}]
                    set g_right [expr {$next_x1 - $cx2}]
                    if {$g_right < 0} { set ok 0; break }
                    set rem [expr {$rem > $g_right ? ($rem - $g_right) : 0}]
                    incr j
                    incr hops
                }
                if {!$ok} { continue }

                set n_sh [expr {[llength $lshifts] + [llength $rshifts]}]
                set max_sh_um [expr {double($L > $R ? $L : $R) / double($::DBU)}]
                set extra_pen 0.0
                foreach sh [concat $lshifts $rshifts] {
                    set ccell [lindex $sh 4]
                    if {[string match "DFF*" $ccell] || [string match "NAND4*" $ccell] || [string match "AOI22*" $ccell]} {
                        set extra_pen [expr {$extra_pen + 0.04}]
                    }
                }
                set score [expr {$dist_um + 0.05 * $n_sh + 0.20 * $max_sh_um + $extra_pen}]
                if {$score < $best_score} {
                    set best_score $score
                    set best [list $score $dist_um $ry $sx $lshifts $rshifts]
                }
            }
        }
    }
    return $best
}

# ------------------------------------------------------------------------------
# Helper: Apply neighbor shifts & clear fillers for a chosen slot on row $ry
# ------------------------------------------------------------------------------
proc apply_slot_shifts {ry sx need_w lshifts rshifts} {
    set orient $::row_orient($ry)
    set occ $::row_occ($ry)

    # Clear fillers overlapping the new buffer slot AND all shifted neighbor destinations
    clear_fillers_in_span $ry $sx [expr {$sx + $need_w}]
    foreach sh [concat $lshifts $rshifts] {
        lassign $sh idx new_x1 sh_dbu cname ccell old_x1 old_x2
        set cw [expr {$old_x2 - $old_x1}]
        clear_fillers_in_span $ry $new_x1 [expr {$new_x1 + $cw}]
    }

    # Execute left shifts outward-first (lshifts is k-1, k-2, ... so reverse it!)
    foreach sh [lreverse $lshifts] {
        lassign $sh idx new_x1 sh_dbu cname ccell old_x1 old_x2
        set cw [expr {$old_x2 - $old_x1}]
        placeInstance $cname [dbu2um $new_x1] [dbu2um $ry] $orient -placed
        set old_entry [lindex $occ $idx]
        lset occ $idx [list $new_x1 [expr {$new_x1 + $cw}] [lindex $old_entry 2] $cname $ccell]
    }

    # Execute right shifts outward-first (rshifts is k, k+1, ... so reverse it!)
    foreach sh [lreverse $rshifts] {
        lassign $sh idx new_x1 sh_dbu cname ccell old_x1 old_x2
        set cw [expr {$old_x2 - $old_x1}]
        placeInstance $cname [dbu2um $new_x1] [dbu2um $ry] $orient -placed
        set old_entry [lindex $occ $idx]
        lset occ $idx [list $new_x1 [expr {$new_x1 + $cw}] [lindex $old_entry 2] $cname $ccell]
    }

    set ::row_occ($ry) [lsort -integer -index 0 $occ]
}

# ------------------------------------------------------------------------------
# Helper: Open +delta_w immediately to the right/left of an existing cell for
# overlap-free 1-step gentle upsizing (without calling ecoPlace!)
# Returns: {ok new_x1 lshifts rshifts}
# ------------------------------------------------------------------------------
proc plan_upsize_space {ry inst_name delta_w max_shift_dbu} {
    set xmin $::row_xmin($ry)
    set xmax $::row_xmax($ry)
    set occ  $::row_occ($ry)
    set m    [llength $occ]
    set idx -1
    for {set i 0} {$i < $m} {incr i} {
        if {[lindex $occ $i 3] eq $inst_name} { set idx $i; break }
    }
    if {$idx < 0} { return [list 0 0 {} {}] }
    lassign [lindex $occ $idx] ix1 ix2 imov iname icell

    # Try opening delta_w to the RIGHT (cell stays at ix1)
    set next_x1 [expr {$idx == $m - 1 ? $xmax : [lindex $occ [expr {$idx + 1}] 0]}]
    set g_right [expr {$next_x1 - $ix2}]
    if {$g_right >= $delta_w} {
        return [list 1 $ix1 {} {}]
    }
    set need_r [expr {$delta_w - $g_right}]
    if {$need_r <= $max_shift_dbu} {
        set ok 1
        set rshifts {}
        set rem $need_r
        set j [expr {$idx + 1}]
        set hops 0
        while {$rem > 0} {
            if {$j >= $m || $hops >= 12} { set ok 0; break }
            lassign [lindex $occ $j] cx1 cx2 cmov cname ccell
            if {!$cmov} { set ok 0; break }
            if {$cx2 + $rem > $xmax} { set ok 0; break }
            lappend rshifts [list $j [expr {$cx1 + $rem}] $rem $cname $ccell $cx1 $cx2]
            set nx1 [expr {$j == $m - 1 ? $xmax : [lindex $occ [expr {$j + 1}] 0]}]
            set gr  [expr {$nx1 - $cx2}]
            if {$gr < 0} { set ok 0; break }
            set rem [expr {$rem > $gr ? ($rem - $gr) : 0}]
            incr j
            incr hops
        }
        if {$ok} {
            return [list 1 $ix1 {} $rshifts]
        }
    }

    # Try opening delta_w to the LEFT (cell shifts left by delta_w to ix1 - delta_w)
    if {$ix1 - $delta_w >= $xmin} {
        set prev_x2 [expr {$idx == 0 ? $xmin : [lindex $occ [expr {$idx - 1}] 1]}]
        set g_left  [expr {$ix1 - $prev_x2}]
        if {$g_left >= $delta_w} {
            return [list 1 [expr {$ix1 - $delta_w}] {} {}]
        }
        set need_l [expr {$delta_w - $g_left}]
        if {$need_l <= $max_shift_dbu} {
            set ok 1
            set lshifts {}
            set rem $need_l
            set i [expr {$idx - 1}]
            set hops 0
            while {$rem > 0} {
                if {$i < 0 || $hops >= 12} { set ok 0; break }
                lassign [lindex $occ $i] cx1 cx2 cmov cname ccell
                if {!$cmov} { set ok 0; break }
                if {$cx1 - $rem < $xmin} { set ok 0; break }
                lappend lshifts [list $i [expr {$cx1 - $rem}] $rem $cname $ccell $cx1 $cx2]
                set px2 [expr {$i == 0 ? $xmin : [lindex $occ [expr {$i - 1}] 1]}]
                set gl  [expr {$cx1 - $px2}]
                if {$gl < 0} { set ok 0; break }
                set rem [expr {$rem > $gl ? ($rem - $gl) : 0}]
                incr i -1
                incr hops
            }
            if {$ok} {
                return [list 1 [expr {$ix1 - $delta_w}] $lshifts {}]
            }
        }
    }
    return [list 0 0 {} {}]
}

# ------------------------------------------------------------------------------
# Main Surgical Filler-Slot ECO Loop (max 5 passes; stops immediately at 0 viol)
# ------------------------------------------------------------------------------
set max_iters 5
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
    puts ">>> (ECO4) Iter $iter: $n_viol max_transition violating nets"
    if {$n_viol == 0} {
        break
    }

    # Sort violating nets from WORST slew to mildest slew so worst NAND4XL gets first pick
    set viol_pairs {}
    foreach nn [array names net_worst] {
        lappend viol_pairs [list $net_worst($nn) $nn]
    }
    set viol_pairs [lsort -real -decreasing -index 0 $viol_pairs]

    # Collect all violating driver names so they stay strictly immovable
    set locked_drivers {}
    foreach pair $viol_pairs {
        set nn [lindex $pair 1]
        set nptr [dbGet -e -p top.nets.name $nn]
        if {$nptr eq "" || $nptr eq "0x0"} { continue }
        set dterms ""
        catch { set dterms [dbGet -e -p $nptr.instTerms.isOutput 1] }
        if {$dterms ne "" && $dterms ne "0x0"} {
            lappend locked_drivers [dbGet [dbGet [lindex $dterms 0].inst].name]
        }
    }

    build_row_map $locked_drivers

    catch {
        setEcoMode -reset
        setEcoMode -batchMode false -updateTiming false -refinePlace false \
            -honorDontUse true -honorDontTouch true -honorFixedStatus true
    }

    set n_moved    0
    set n_buffered 0
    set n_upsized  0
    set n_shifted_total 0

    foreach pair $viol_pairs {
        lassign $pair act_slew net_name
        set net_ptr [dbGet -e -p top.nets.name $net_name]
        if {$net_ptr eq "" || $net_ptr eq "0x0"} { continue }

        set drv_terms ""
        catch { set drv_terms [dbGet -e -p $net_ptr.instTerms.isOutput 1] }
        if {$drv_terms eq "" || $drv_terms eq "0x0"} { continue }
        set drv_term     [lindex $drv_terms 0]
        set drv_inst_ptr [dbGet $drv_term.inst]
        set drv_inst     [dbGet $drv_inst_ptr.name]
        set drv_cell     [dbGet $drv_inst_ptr.cell.name]
        set drv_pin      [dbGet $drv_term.name]
        set drv_pt       [lindex [dbGet $drv_inst_ptr.pt] 0]
        set dx           [um2dbu [lindex $drv_pt 0]]
        set dy           [um2dbu [lindex $drv_pt 1]]

        if {[string match "*sram*" $drv_cell] || [string match "TLAT*" $drv_cell]} {
            continue
        }

        set sink_terms ""
        catch { set sink_terms [dbGet -e -p $net_ptr.instTerms.isInput 1] }
        set n_sinks [llength $sink_terms]

        set did_action 0

        # ------------------------------------------------------------------
        # Case 1: Single BUF*/CLKBUF* sink -> move directly into legal slot
        # ------------------------------------------------------------------
        if {$n_sinks == 1 && $sink_terms ne "0x0" && $sink_terms ne ""} {
            set sink_inst_ptr [dbGet [lindex $sink_terms 0].inst]
            set sink_inst     [dbGet $sink_inst_ptr.name]
            set sink_cell     [dbGet $sink_inst_ptr.cell.name]

            if {[string match "BUF*" $sink_cell] || [string match "CLKBUF*" $sink_cell]} {
                set sink_box [lindex [dbGet $sink_inst_ptr.box] 0]
                set sx_old   [um2dbu [lindex $sink_box 0]]
                set sy_old   [um2dbu [lindex $sink_box 1]]
                set sw_dbu   [expr {[um2dbu [lindex $sink_box 2]] - $sx_old}]
                set cur_dist [expr {(abs($sx_old - $dx) + abs($sy_old - $dy)) / double($::DBU)}]

                if {$cur_dist > 2.0} {
                    set req_site   [dbGet $sink_inst_ptr.cell.site.name]
                    set req_orient [dbGet $sink_inst_ptr.orient]
                    # Temporarily vacate sink's current slot so it frees space
                    set old_entry [row_map_remove_inst $sy_old $sink_inst]

                    # Tier 1: max_shift <= 1.0um, +/-3 rows, +/-8um (strictly honoring techSite & orient!)
                    set sol [find_best_slot $dx $dy $sw_dbu [um2dbu 1.0] 3 [um2dbu 8.0] $req_site $req_orient]
                    # Tier 2 fallback: max_shift <= 1.6um, +/-5 rows, +/-14um
                    if {$sol eq "" || [lindex $sol 1] >= $cur_dist - 0.4} {
                        set sol2 [find_best_slot $dx $dy $sw_dbu [um2dbu 1.6] 5 [um2dbu 14.0] $req_site $req_orient]
                        if {$sol2 ne "" && ($sol eq "" || [lindex $sol2 1] < [lindex $sol 1])} {
                            set sol $sol2
                        }
                    }

                    if {$sol ne "" && [lindex $sol 1] < $cur_dist - 0.2} {
                        lassign $sol score new_dist ry new_x lshifts rshifts
                        set orient $::row_orient($ry)
                        apply_slot_shifts $ry $new_x $sw_dbu $lshifts $rshifts
                        placeInstance $sink_inst [dbu2um $new_x] [dbu2um $ry] $orient -placed
                        row_map_insert_entry $ry [list $new_x [expr {$new_x + $sw_dbu}] 0 $sink_inst $sink_cell]
                        set nsh [expr {[llength $lshifts] + [llength $rshifts]}]
                        incr n_shifted_total $nsh
                        incr n_moved
                        set did_action 1
                        puts [format "    \[MOVE-SLOT\] %-22s (%-6s) %.2fum -> %.2fum @(%s,%s %s) shifts=%d near %s (%s) slew=%s" \
                            $sink_inst $sink_cell $cur_dist $new_dist [dbu2um $new_x] [dbu2um $ry] $orient $nsh $drv_inst $drv_cell $act_slew]
                    } else {
                        # Restore old occupancy if no closer slot found
                        if {$old_entry ne ""} {
                            row_map_insert_entry $sy_old $old_entry
                        }
                    }
                }

                # If already very close (<= 2.0um) on iter >= 2 and STILL violating, try safe 1-step gentle upsize
                if {!$did_action && $iter >= 2} {
                    # Guard against upstream cascade: check max input slew on driver's input pins
                    set max_in_slew 0.0
                    catch {
                        foreach it [dbGet -e -p $drv_inst_ptr.instTerms.isInput 1] {
                            set s [get_property [get_pins [dbGet $it.name]] slew_max_fall]
                            if {[string is double -strict $s] && $s > $max_in_slew} { set max_in_slew $s }
                            set sr [get_property [get_pins [dbGet $it.name]] slew_max_rise]
                            if {[string is double -strict $sr] && $sr > $max_in_slew} { set max_in_slew $sr }
                        }
                    }
                    set gentle ""
                    switch -- $drv_cell {
                        "NAND4XL" { set gentle "NAND4X1" }
                        "NAND4X1" { set gentle "NAND4X2" }
                        "NAND4X2" { set gentle "NAND4X4" }
                        "AOI22XL" { set gentle "AOI22X1" }
                        "AOI22X1" { set gentle "AOI22X2" }
                        "BUFX2"   { set gentle "BUFX4" }
                        "BUFX3"   { set gentle "BUFX4" }
                        "BUFX4"   { set gentle "BUFX6" }
                        "BUFX6"   { set gentle "BUFX8" }
                    }
                    set slew_lim [expr {($drv_cell eq "NAND4XL" || $drv_cell eq "AOI22XL") ? 0.27 : 0.22}]
                    if {$iter >= 3} { set slew_lim 0.30 }
                    if {$gentle ne "" && $max_in_slew < $slew_lim} {
                        set gptr [dbGet -e -p head.libCells.name $gentle]
                        if {$gptr ne "" && $gptr ne "0x0"} {
                            set old_w [um2dbu [dbGet $drv_inst_ptr.cell.size_x]]
                            set new_w [um2dbu [dbGet $gptr.size_x]]
                            set dw    [expr {$new_w - $old_w}]
                            if {$dw <= 0} {
                                if {![catch { ecoChangeCell -inst $drv_inst -cell $gentle } err]} {
                                    puts [format "    \[GENTLE-UP\] %s (%s -> %s, dw=0) cur_dist=%.2fum in_slew=%.3f slew=%s" \
                                        $drv_inst $drv_cell $gentle $cur_dist $max_in_slew $act_slew]
                                    incr n_upsized
                                    set did_action 1
                                }
                            } else {
                                lassign [plan_upsize_space $dy $drv_inst $dw [um2dbu 1.2]] ok_u new_dx lsh rsh
                                if {$ok_u} {
                                    apply_slot_shifts $dy $new_dx $new_w $lsh $rsh
                                    if {![catch { ecoChangeCell -inst $drv_inst -cell $gentle } err]} {
                                        placeInstance $drv_inst [dbu2um $new_dx] [dbu2um $dy] $::row_orient($dy) -placed
                                        row_map_remove_inst $dy $drv_inst
                                        row_map_insert_entry $dy [list $new_dx [expr {$new_dx + $new_w}] 0 $drv_inst $gentle]
                                        set nsh [expr {[llength $lsh] + [llength $rsh]}]
                                        incr n_shifted_total $nsh
                                        puts [format "    \[GENTLE-UP\] %s (%s -> %s, dw=%.2fum, shifts=%d) cur_dist=%.2fum in_slew=%.3f slew=%s" \
                                            $drv_inst $drv_cell $gentle [expr {double($dw)/$::DBU}] $nsh $cur_dist $max_in_slew $act_slew]
                                        incr n_upsized
                                        set did_action 1
                                    }
                                }
                            }
                        }
                    }
                }
                # Never insert a duplicate 2nd BUFX2 in series on a single-BUF net!
                continue
            }
        }

        # ------------------------------------------------------------------
        # Case 2: Driver itself is a BUF* -> gentle upsize in place
        # ------------------------------------------------------------------
        if {!$did_action && [regexp {^(BUF|CLKBUF)(X1|X2|X3|X4|X6|X8|X12)$} $drv_cell _ bbase bdrv]} {
            set next_b ""
            switch -- $bdrv {
                "X1"  { set next_b "${bbase}X2" }
                "X2"  { set next_b "${bbase}X4" }
                "X3"  { set next_b "${bbase}X4" }
                "X4"  { set next_b "${bbase}X6" }
                "X6"  { set next_b "${bbase}X8" }
                "X8"  { set next_b "${bbase}X12" }
                "X12" { set next_b "${bbase}X16" }
            }
            set gptr [dbGet -e -p head.libCells.name $next_b]
            if {$gptr ne "" && $gptr ne "0x0"} {
                set old_w [um2dbu [dbGet $drv_inst_ptr.cell.size_x]]
                set new_w [um2dbu [dbGet $gptr.size_x]]
                set dw    [expr {$new_w - $old_w}]
                lassign [plan_upsize_space $dy $drv_inst [expr {$dw > 0 ? $dw : 0}] [um2dbu 1.2]] ok_u new_dx lsh rsh
                if {$dw <= 0 || $ok_u} {
                    if {$dw > 0} { apply_slot_shifts $dy $new_dx $new_w $lsh $rsh }
                    if {![catch { ecoChangeCell -inst $drv_inst -cell $next_b } err]} {
                        if {$dw > 0} {
                            placeInstance $drv_inst [dbu2um $new_dx] [dbu2um $dy] $::row_orient($dy) -placed
                            row_map_remove_inst $dy $drv_inst
                            row_map_insert_entry $dy [list $new_dx [expr {$new_dx + $new_w}] 0 $drv_inst $next_b]
                        }
                        puts "    \[UPSIZE-BUF\] $drv_inst ($drv_cell -> $next_b) net=$net_name slew=$act_slew"
                        incr n_upsized
                        set did_action 1
                    }
                }
            }
        }

        # ------------------------------------------------------------------
        # Case 3: No BUF sink yet (e.g. AOI22* -> NAND4*) -> insert BUFX2
        #         directly into an exact legal CoreSiteDouble (R0) slot!
        # ------------------------------------------------------------------
        if {!$did_action} {
            set bufx2_site [dbGet $bufx2_ptr.site.name]
            set sol [find_best_slot $dx $dy $::BUFX2_W [um2dbu 1.0] 3 [um2dbu 8.0] $bufx2_site "R0"]
            if {$sol eq ""} {
                set sol [find_best_slot $dx $dy $::BUFX2_W [um2dbu 1.6] 5 [um2dbu 14.0] $bufx2_site "R0"]
            }
            if {$sol ne ""} {
                lassign $sol score new_dist ry new_x lshifts rshifts
                set orient $::row_orient($ry)
                apply_slot_shifts $ry $new_x $::BUFX2_W $lshifts $rshifts
                set fx_um [dbu2um $new_x]
                set fy_um [dbu2um $ry]
                if {![catch { ecoAddRepeater -term $drv_pin -cell BUFX2 -loc [list $fx_um $fy_um] } err]} {
                    # Locate newly inserted BUFX2 via driver's output net
                    set new_buf ""
                    catch {
                        set dnet [dbGet [dbGet -e -p top.insts.instTerms.name $drv_pin].net]
                        set nsin [dbGet -e -p $dnet.instTerms.isInput 1]
                        if {$nsin ne "" && $nsin ne "0x0"} {
                            set new_buf [dbGet [dbGet [lindex $nsin 0].inst].name]
                        }
                    }
                    if {$new_buf ne ""} {
                        placeInstance $new_buf $fx_um $fy_um $orient -placed
                        row_map_insert_entry $ry [list $new_x [expr {$new_x + $::BUFX2_W}] 0 $new_buf "BUFX2"]
                    }
                    set nsh [expr {[llength $lshifts] + [llength $rshifts]}]
                    incr n_shifted_total $nsh
                    incr n_buffered
                    puts [format "    \[ADD-SLOT\]  term=%-14s (%-7s) -> %-22s dist=%.2fum @(%s,%s %s) shifts=%d net=%s slew=%s" \
                        $drv_pin $drv_cell $new_buf $new_dist $fx_um $fy_um $orient $nsh $net_name $act_slew]
                } else {
                    puts "    \[WARN\] ecoAddRepeater $drv_pin failed: $err"
                }
            } else {
                puts "    \[WARN\] No legal slot found for $drv_pin ($drv_cell) net=$net_name slew=$act_slew"
            }
        }
    }

    puts ">>> (ECO4) Iter $iter applied: moved=$n_moved, buffered=$n_buffered, upsized=$n_upsized, neighbor_shifts=$n_shifted_total"
    if {$n_moved == 0 && $n_buffered == 0 && $n_upsized == 0} {
        break
    }

    puts ">>> (ECO4) Iter $iter: checkPlace (NO ecoPlace!) + clean ECO routeDesign"
    checkPlace $WORK/checkPlace_iter${iter}.rpt

    setNanoRouteMode -routeWithEco true
    setNanoRouteMode -routeWithTimingDriven false
    setNanoRouteMode -routeWithSiDriven false
    setNanoRouteMode -drouteFixAntenna true
    routeDesign
    setNanoRouteMode -routeWithEco false
}

# ------------------------------------------------------------------------------
# Final Clean Sign-off Flow (Filler-free LEC netlist -> Re-add Fillers -> DRC)
# ------------------------------------------------------------------------------
puts ">>> (ECO4) Final multi-cut via + DRC fix"
setNanoRouteMode -droutePostRouteSwapVia multiCut
setNanoRouteMode -drouteFixAntenna true
ecoRoute -fix_drc

puts ">>> (ECO4) Exporting filler-free netlist for LEC & GLS"
catch { deleteFiller -prefix FILL }
catch { deleteFiller -prefix FILLER }
saveNetlist $OUT_DIR/${DESIGN}_pnr_lec.v

puts ">>> (ECO4) Re-adding physical fillers cleanly + final ecoRoute -fix_drc"
addFiller -cell {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1} -prefix FILL -doDRC true
ecoRoute -fix_drc

checkPlace $RPT_ROOT/route/checkPlace_final.rpt

puts ">>> (ECO4) Physical Sign-off Verification (DRC / Antenna / Connectivity)"
verify_drc -limit 1000 -report $RPT_ROOT/route/drc_fixed.rpt
verifyProcessAntenna -report $RPT_ROOT/route/antenna.rpt
verifyConnectivity -type all -error 1000 -warning 50 -report $RPT_ROOT/route/connectivity.rpt

puts ">>> (ECO4) RC Extraction + Final 2-Corner Sign-off Timing & Power"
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

puts ">>> (ECO4) Exporting per-view Post-CTS SDCs for Tempus 23.14"
catch { write_sdc -view view_setup $OUT_DIR/soc_postcts_setup.sdc }
catch { write_sdc -view view_hold  $OUT_DIR/soc_postcts_hold.sdc }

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
puts ">>> ECO4 FILLER-SLOT SURGICAL SIGNOFF DONE ($RUN_TAG)"
puts "=============================================================="
exit
