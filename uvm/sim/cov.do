# Batch QuestaSim coverage run script
onbreak {resume}
if {![info exists UCDB_FILE]} {
    set UCDB_FILE "cov/top.ucdb"
}
coverage save -onexit $UCDB_FILE
run -all
quit -f
