# ==============================================================================
# run_voltus_irdrop.tcl - Static IR-drop / power-integrity sign-off
# Project : Chuyen de VM1 - Physical Design Final Project
# Design  : soc_top (GPDK45)
#
# The Voltus rail-analysis engine is invoked inside Innovus 21.19 (this is the
# same engine used in the course LAB "SIGN OFF" flow). Restore the routed and
# extracted database produced by scripts/run_innovus_soc.tcl first.
#
# Usage (from the project root):
#   innovus -no_gui -files scripts/run_voltus_irdrop.tcl \
#           -log reports/pnr/voltus.log < /dev/null
#
# KNOWN LIMITATION (LEGACY IN-INNOVUS FLOW): Innovus 21.19 lacked a prebuilt .cl
# library for GPDK45. True standalone Voltus 23.14 static IR-drop sign-off with
# on-the-fly QRC techonly PGV generation is implemented in:
#   scripts/run_voltus_standalone.tcl
# ==============================================================================

set DESIGN soc_top
set SCRIPT_DIR [file dirname [file normalize [info script]]]
set SOC_ROOT   [file normalize [file join $SCRIPT_DIR ..]]
set DBS        $SOC_ROOT/work_pnr/DBS
set RPT        $SOC_ROOT/reports/pnr/signoff
file mkdir $RPT

if {![file exists $DBS/signoff.enc.dat]} {
    error "Missing $DBS/signoff.enc.dat - run scripts/run_innovus_soc.tcl first"
}

puts ">>> (VOLTUS) restore $DBS/signoff.enc.dat"
restoreDesign $DBS/signoff.enc.dat $DESIGN

puts ">>> (VOLTUS) switching activity + static power analysis"
catch { set_default_switching_activity -input_activity 0.10 -global_activity 0.10 }
catch { set_power_analysis_mode -method static }
catch { report_power -outfile $RPT/voltus_power.rpt }

puts ">>> (VOLTUS) power pads from the actual die box"
set box [dbGet top.fPlan.box]
while {[llength $box] == 1 && [llength [lindex $box 0]] > 1} {
    set box [lindex $box 0]
}
set bx1 [lindex $box 0]
set by1 [lindex $box 1]
set bx2 [lindex $box 2]
set by2 [lindex $box 3]
set px1 [expr {$bx1 + 0.10 * ($bx2 - $bx1)}]
set py1 [expr {$by1 + 0.10 * ($by2 - $by1)}]
set px2 [expr {$bx1 + 0.90 * ($bx2 - $bx1)}]
set py2 [expr {$by1 + 0.90 * ($by2 - $by1)}]
set fp [open $RPT/VDD.pp w]
puts $fp "$px1 $py1 Metal5"
puts $fp "$px2 $py1 Metal5"
puts $fp "$px1 $py2 Metal5"
puts $fp "$px2 $py2 Metal5"
close $fp
catch { set_power_pads -reset }
catch { set_power_pads -net VDD -format xy -file $RPT/VDD.pp }

puts ">>> (VOLTUS) static rail analysis"
if {[catch {
    set_rail_analysis_mode -method static -accuracy hd
    analyze_rail VDD -type net -output $RPT/rail_analysis
} err]} {
    puts "WARN: rail analysis unavailable: $err"
    puts "WARN: GPDK45 has no .cl current library -> IR drop = N/A"
}

catch { report_ir_drop > $RPT/ir_drop.rpt }
catch { report_power -rail_analysis_format voltus > $RPT/power_voltus.rpt }

saveDesign $DBS/signoff_voltus.enc

puts "=============================================================="
puts ">>> VOLTUS DONE. Reports: $RPT"
puts "=============================================================="
exit
