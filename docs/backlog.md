# Backlog — MiniSoC AES (13 semanas, cronograma revisado em 27/10/2026)

| Sem | Entrega | Tema | Critério de aceite | Estado |
|---|---|---|---|---|
| 1 | concluída | Kick-off, estudo e ambiente | Clone limpo + fluxo mínimo com um comando | ✅ `w01` |
| 2 | 30/10 | S-box, SubBytes, ShiftRows (+ inversas) | 256 entradas da S-box + Apêndice B; lint limpo | ✅ `w02` |
| 3 | 06/11 | Microarquitetura v1.0 + MixColumns, AddRoundKey e inversas | Apêndices B e C.1; defesa | ✅ `w03` |
| 4 | 13/11 | `key_exp` (pré-computada) + `dp` | FIPS-197 nos dois sentidos | ✅ `w04` |
| 5 | 20/11 | SPI + banco de registradores + PLL mock | R/W de todos os registradores; PLL nos 4 divisores | ✅ `w05` |
| 6 | 27/11 | Memória + `aes_top` (os 6 modos já) + modelo em Python | 1, 2 e 256 blocos contra o modelo; ERROR | ✅ `w06` |
| 7 | 04/12 | `minisoc_top`, CDC, teste de ponta a ponta | 14 passos da seção 9; tag `rtl-v1.0` | ✅ `w07` |
| 8 | 11/12 | Síntese baseline (DC) | Sem erros/latches; timing ou plano de correção | ✅ `w08` (clk 2 GHz com plano) |
| 9 | 18/12 | Equivalência (Formality) + diagnóstico | Equivalência sem pontos não casados | ✅ `w09` |
| 10 | 08/01 | Modos restantes + issues do verificador, `rtl-v1.1` | Seis modos + nova equivalência | modos já feitos; falta issues |
| 11 | 15/01 | Arquitetura de energia + UPF | UPF sem erros; simulação power-aware | — |
| 12 | 22/01 | Power gating + clock gating, `rtl-v2.0` | Funcionalidade da v1.1 preservada | — |
| 13 | 29/01 | Síntese low power + apresentação final | Ganhos e custos quantificados | — |

## Pendências

- Timing do `clk` a 2 GHz: mux de leitura do status no SPI (−1,07 ns). Plano: registrar o mux antes do `rdata_q`.
- `sys_clk`: folga de 0,02 ns em 250 MHz no incremento de 64 bits do CTR. Plano: dividir o somador.
- 1 violação de max capacitance (`u_aes/n95`).
- Confirmar com o instrutor: formato da resposta da leitura SPI (dado alinhado ao campo DATA, bits 31:0).
