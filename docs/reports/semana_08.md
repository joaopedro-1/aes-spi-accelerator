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

## Resultados (16/12, DC X-2025.06-SP2, `sys_clk` = 4 ns)

| Métrica | Valor |
|---|---|
| Área de células / total (com rede) | 75.341 / 105.565 µm² |
| Células folha | 28.496 (25.693 combinacionais, 2.803 flip-flops) |
| Flip-flops / latches | 2.803 / 0 |
| Slack `sys_clk` (4 ns, 250 MHz) | +0,07 ns, 0 caminhos violados |
| Slack `clk` (0,5 ns, 2 GHz) | −0,99 ns, 394 caminhos violados (TNS −117,12 ns) |
| Slack `spi_sclk` (40 ns) | +7,86 ns |
| `mem_clk` | sem caminhos (só chega na memória, que é caixa-preta) |
| Hold | sem violação |
| Regras elétricas | sem violação de max capacitance/transition |
| Potência total | 292 mW (dinâmica 285 mW, fuga 6,9 mW) |
| Tempo de compilação | 105 s |

Números da rodada de 17/12, depois da revisão (trava de configuração com BUSY no SPI). A rodada de 16/12
tinha dado `sys_clk` +0,02 ns, `clk` −1,07 ns, 106.424 µm² e 1 max capacitance em `u_aes/n95`.

Área por bloco (células, rodada de 16/12):

| Bloco | Área (µm²) | % |
|---|---|---|
| `u_aes` total | 68.645 | 90,2 |
| `u_aes/u_dp` (cifra + decifra) | 35.354 | 46,5 |
| `u_aes/u_key_exp` (11 chaves de 128 bits) | 21.771 | 28,6 |
| `u_spi` (banco de registradores) | 7.096 | 9,3 |

No `u_dp`, os 16 S-boxes diretos e os 16 inversos ocupam ~14.300 µm² cada conjunto (~890 µm² por S-box).

## Análise

- **`sys_clk` fecha em 250 MHz com folga zero.** O caminho crítico não é a rodada do AES, é o incremento de 64 bits do
  contador do CTR (`ctr_q[8]` → `ctr_q[60]`, 25 níveis). Para subir a frequência, o primeiro passo é quebrar esse
  somador (dois de 32 bits com carry registrado), depois olhar a rodada.
- **`clk` a 2 GHz não fecha** (pior caminho 1,49 ns, 5 níveis): `gray_sync_q` → mux de leitura → `rdata_q` do SPI.
  0,5 ns é agressivo para SAED32. Como esse caminho só é usado por uma leitura SPI (1,6 µs por frame), dá para
  declarar multicycle ou registrar o status antes do mux numa revisão.
- **Potência:** quase toda no nível de topo (276 mW de chaveamento), isto é, a rede de clock de 2 GHz chegando aos
  registradores do SPI e aos sincronizadores. O AES gasta ~10 mW em 250 MHz. Clock gating no banco de
  registradores e no `clk` é o assunto das semanas 11-12.
- **`key_exp` é 29% da área** por guardar as 11 chaves (1.408 FFs). É o preço da decisão da semana 4
  (pré-computar para a decifra); on-the-fly com expansão inversa reduziria isso.
- Os avisos `UCN-1` (rede ligada a várias portas) vêm do `shift_rows` e do `blocks_done_o`, que são só fios; não
  afetam a função.
