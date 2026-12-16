# Sintese baseline do minisoc_top (semana 8). Rodar da raiz: make syn
#   dc_shell -f syn/run_dc.tcl  (SYS_PERIOD opcional: -x "set SYS_PERIOD 2.0")
source syn/files.tcl
if {![info exists SYS_PERIOD]} { set SYS_PERIOD 4.0 }

set_app_var search_path    [concat . $LIB_DIR $search_path]
set_app_var target_library $LIB_NAME
set_app_var link_library   [list * $LIB_NAME]
set_svf syn/results/$TOP.svf                      ;# guia para o Formality (semana 9)
define_design_lib WORK -path ./WORK

if {![analyze -format sverilog $RTL_FILES]} { puts "ERRO: analyze"; exit 1 }
elaborate $TOP
current_design $TOP
if {![link]} { puts "ERRO: link"; exit 1 }

set_dont_touch [get_cells {u_pll u_mem}]          ;# caixas-pretas
check_design > syn/reports/check_design.rpt

source syn/minisoc_top.sdc
check_timing > syn/reports/check_timing.rpt

compile_ultra -no_autoungroup

change_names -rules verilog -hierarchy
write -format verilog -hierarchy -output syn/results/${TOP}_netlist.v
write -format ddc     -hierarchy -output syn/results/$TOP.ddc
write_sdc syn/results/$TOP.sdc
set_svf -off

report_qor                                        > syn/reports/qor.rpt
report_area -hierarchy -nosplit                   > syn/reports/area.rpt
report_timing -max_paths 10 -nosplit              > syn/reports/timing.rpt
foreach c {clk sys_clk spi_sclk mem_clk} {
  report_timing -group $c -nosplit                > syn/reports/timing_$c.rpt
}
report_constraint -all_violators -nosplit         > syn/reports/violators.rpt
report_power -hierarchy -nosplit                  > syn/reports/power.rpt
report_reference -nosplit                         > syn/reports/reference.rpt

set f [open syn/reports/resumo.txt w]
puts $f "sys_clk_period_ns=$SYS_PERIOD lib=$LIB_NAME"
puts $f "flip_flops=[sizeof_collection [all_registers -edge_triggered]]"
puts $f "latches=[sizeof_collection [all_registers -level_sensitive]]"
close $f
exit
