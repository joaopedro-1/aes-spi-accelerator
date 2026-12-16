# Semana 8 — Síntese baseline (Design Compiler)

## O que foi feito

- `syn/run_dc.tcl`, `syn/minisoc_top.sdc`, `syn/files.tcl`, `syn/bb/minisoc_bb.sv`.
- Alvo `make syn` (logs em `syn/logs/`, relatórios em `syn/reports/`, netlist e SVF em `syn/results/`).
- Biblioteca SAED32 RVT, canto típico: `saed32rvt_tt1p05v25c.db` (1,05 V, 25 °C).

## Decisões

- **PLL e memória como caixa-preta.** O PLL mock é modelo de integração (LIM-PLL-01) e a memória 1024 x 32
  seria uma macro SRAM. Sintetizada em flip-flops ela vira ~33 mil FFs, domina área e potência e deixa a
  compilação lenta. Os módulos entram só com as portas (`syn/bb/minisoc_bb.sv`) e com `set_dont_touch`.
- **sys_clk**: `create_clock` no pino `u_pll/sys_clk_o`, período de 4 ns (/8 = 250 MHz) nesta rodada.
- **Grupos assíncronos**: `clk`, `sys_clk`, `spi_sclk` e `mem_clk`, todos separados. As travessias passam
  pelos sincronizadores da semana 7.
- `rst_n` com false path (os resets internos saem de sincronizadores).
- IO com 30% do período, fronteira da memória com 10% (setup) e 30% (clock-to-q).
- `compile_ultra -no_autoungroup` para manter a hierarquia nos relatórios. O SVF é gravado para a semana 9.

## Resultados

Preencher com `syn/reports/qor.rpt`, `area.rpt`, `power.rpt` e `resumo.txt`:

| Métrica | Valor |
|---|---|
| Área total | |
| Flip-flops / latches | / 0 |
| Slack `sys_clk` (4 ns) | |
| Slack `clk` (0,5 ns) | |
| Slack `spi_sclk` / `mem_clk` | |
| Potência total | |

## Leitura esperada

- `sys_clk`: o caminho crítico é uma rodada inteira em um ciclo (SubBytes → ShiftRows → MixColumns → XOR da
  chave, mais o mux de modo). Se não fechar em 4 ns, a saída é registrar a entrada do S-box ou dividir a rodada
  em 2 ciclos.
- `clk` a 2 GHz (0,5 ns) é agressivo para SAED32: o mux de leitura do banco de registradores (16 x 32 bits)
  deve violar. Como os acessos vêm do SPI (1,6 µs por frame), dá para tratar como multicycle numa revisão.
