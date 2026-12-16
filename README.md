# Acelerador AES-128 com interface SPI (MiniSoC AES)

Projeto Hands-on da Residência em Microeletrônica, trilha RTL (13 semanas, até 29/01/2027).
Especificação: Block Guide MiniSoC AES v1.0.0 (não versionado aqui).

## Estrutura (seção 10 do Block Guide)

| Pasta | Conteúdo |
|---|---|
| `rtl/minisoc_aes/` | AES engine: `minisoc_aes_top` (FSM + modos), `minisoc_aes_dp` (rodadas), `minisoc_aes_key_exp` e as transformações |
| `rtl/minisoc_spi/` | `minisoc_spi`: SPI modo 0 + banco de registradores |
| `rtl/minisoc_pll/` | `minisoc_pll_mock`: modelo de integração do PLL |
| `rtl/minisoc_mem/` | `minisoc_memory`: 1024 × 32, single-port |
| `rtl/minisoc_top.sv` | topo: CLK, RESET, SPI e MEMORY DATA |
| `tb/` | testbenches, `tb/ref/` modelo de referência em Python, `tb/vectors/` vetores gerados |
| `syn/` | Design Compiler: script, SDC, caixas-pretas, relatórios e netlist |
| `formal/` | Formality: scripts e relatórios |
| `docs/` | microarquitetura, backlog e relatórios semanais (`docs/reports/semana_XX.md`) |

## Como executar

```
source /Tools/synopsys-scripts/snps.sh
make tudo        # lint + VCS de todos os TBs, síntese (DC) e Formality
```

| Alvo | O que faz |
|---|---|
| `make` | lint + simulação de todos os testbenches (`TEST PASSED` em cada um) |
| `make semana0N` | só os testbenches da semana N (2 a 7) |
| `make syn` | síntese baseline (SAED32 RVT, `sys_clk` 250 MHz) |
| `make fm` | equivalência RTL × netlist (precisa do `make syn`) |
| `make fm-diag` | exercício de diagnóstico do Formality (erro de propósito no RTL) |
| `make vectors` | regera `tb/vectors/aes_top.hex` com o modelo em Python |

Ferramentas: VCS X-2025.06-SP2, Design Compiler X-2025.06-SP2, Formality X-2025.06-SP3.

## Tags

`w01` a `w09` (uma por semana), `rtl-v1.0` (entrega ao verificador parceiro, semana 7).
