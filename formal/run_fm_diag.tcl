# Exercicio de diagnostico (semana 9): o mesmo fluxo do run_fm.tcl, mas a referencia
# usa uma copia do minisoc_aes_top com um erro de proposito (contador do CTR soma 2).
# O netlist continua o da sintese. Esperado: FAILED, com os pontos ctr_q como falhos.
# Rodar da raiz: make fm-diag (o Makefile gera formal/diag/minisoc_aes_top.sv)
source syn/files.tcl
set idx [lsearch -exact $RTL_FILES rtl/minisoc_aes/minisoc_aes_top.sv]
set RTL_FILES [lreplace $RTL_FILES $idx $idx formal/diag/minisoc_aes_top.sv]
set R formal/reports/diag

set_app_var search_path [concat . $LIB_DIR $search_path]
set_svf syn/results/$TOP.svf
read_db $LIB_DIR/$LIB_NAME

read_sverilog -r $RTL_FILES
set_black_box r:/WORK/minisoc_pll_mock
set_black_box r:/WORK/minisoc_memory
set_top r:/WORK/$TOP

read_verilog -i syn/results/${TOP}_netlist.v
set_black_box i:/WORK/minisoc_pll_mock
set_black_box i:/WORK/minisoc_memory
set_top i:/WORK/$TOP

match
set ok [verify]
report_status                       > $R/status.rpt
report_failing_points               > $R/failing.rpt
analyze_points -failing             > $R/analyze.rpt

puts "=== DIAGNOSTICO: verify [expr {$ok ? {SUCCEEDED (o erro nao foi visto!)} : {FAILED, como esperado}}] ==="
exit [expr {$ok ? 1 : 0}]
