# Restricoes do minisoc_top (semana 8). SYS_PERIOD vem do run_dc.tcl.
if {![info exists SYS_PERIOD]} { set SYS_PERIOD 4.0 }

# clocks de entrada
create_clock -name clk      -period 0.5  [get_ports clk]        ;# 2 GHz (REQ-CLK-01)
create_clock -name spi_sclk -period 40.0 [get_ports spi_sclk]   ;# 25 MHz (REQ-SPI-01)
create_clock -name mem_clk  -period 5.0  [get_ports mem_clk]    ;# 200 MHz

# sys_clk sai da caixa-preta do PLL: clock novo no pino de saida.
# O divisor e programavel, cada rodada usa um periodo (/8 = 4 ns por padrao).
create_clock -name sys_clk -period $SYS_PERIOD [get_pins u_pll/sys_clk_o]

set_clock_uncertainty 0.05 [all_clocks]

# os 4 dominios sao assincronos entre si, as travessias passam por sincronizadores
set_clock_groups -asynchronous \
  -group clk -group sys_clk -group spi_sclk -group mem_clk

# reset externo assincrono (os resets internos saem de sincronizadores)
set_false_path -from [get_ports rst_n]

# IO: 30% do periodo para o mundo externo
set_input_delay  -clock spi_sclk 12.0 [get_ports {spi_cs_n spi_mosi}]
set_output_delay -clock spi_sclk 12.0 [get_ports spi_miso]
set_input_delay  -clock mem_clk  1.5  [get_ports {mem_i_data* mem_i_wr_en mem_i_addr*}]
set_output_delay -clock mem_clk  1.5  [get_ports mem_o_data*]

# fronteira das caixas-pretas: a memoria registra a entrada e sai de FF (leitura sincrona)
set_output_delay -clock sys_clk [expr {0.1*$SYS_PERIOD}] [get_pins {u_mem/aes_wr_en_i u_mem/aes_addr_i* u_mem/aes_data_i*}]
set_input_delay  -clock sys_clk [expr {0.3*$SYS_PERIOD}] [get_pins u_mem/aes_data_o*]
set_output_delay -clock clk 0.05 [get_pins {u_pll/enable_i u_pll/div_sel_i*}]
set_input_delay  -clock clk 0.15 [get_pins u_pll/locked_o]

set_load 0.01 [all_outputs]
