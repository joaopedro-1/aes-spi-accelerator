# Equivalencia RTL x netlist do DC (semana 9). Rodar da raiz depois do make syn: make fm
source syn/files.tcl

set_app_var search_path [concat . $LIB_DIR $search_path]
set_svf syn/results/$TOP.svf                      ;# transformacoes feitas pelo DC

read_db $LIB_DIR/$LIB_NAME

# referencia: o mesmo RTL que entrou na sintese. PLL e memoria sao caixa-preta dos
# dois lados: as portas delas viram pontos de comparacao.
read_sverilog -r $RTL_FILES
set_black_box r:/WORK/minisoc_pll_mock
set_black_box r:/WORK/minisoc_memory
set_top r:/WORK/$TOP

# implementacao: netlist mapeado
read_verilog -i syn/results/${TOP}_netlist.v
set_black_box i:/WORK/minisoc_pll_mock
set_black_box i:/WORK/minisoc_memory
set_top i:/WORK/$TOP

match
report_unmatched_points           > formal/reports/unmatched.rpt

set ok [verify]
report_status                     > formal/reports/status.rpt
report_failing_points             > formal/reports/failing.rpt
report_unverified_points          > formal/reports/unverified.rpt
report_aborted_points             > formal/reports/aborted.rpt
report_svf_operation -status rejected > formal/reports/svf_rejected.rpt
report_black_boxes                > formal/reports/black_boxes.rpt

puts "=== FORMALITY: [expr {$ok ? {SUCCEEDED} : {FAILED}}] ==="
exit [expr {$ok ? 0 : 1}]
