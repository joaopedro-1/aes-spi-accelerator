# Semana 9 — Equivalência formal (Formality)

## O que foi feito

- `formal/run_fm.tcl` e alvo `make fm` (roda depois do `make syn`).
- Relatórios em `formal/reports/`, log em `formal/logs/fm.log`.

## Fluxo

1. `set_svf syn/results/minisoc_top.svf`: o guia do DC (nomes trocados, FSM recodificada, registradores
   fundidos ou invertidos, datapath).
2. `read_db` com a SAED32.
3. Referência: o mesmo RTL da síntese (`read_sverilog -r`), `set_top r:/WORK/minisoc_top`.
4. Implementação: netlist do DC (`read_verilog -i`), `set_top i:/WORK/minisoc_top`.
5. PLL e memória como caixa-preta dos dois lados (`set_black_box`): as portas delas viram pontos de comparação,
   então o Formality confere tudo o que entra nelas.
6. `match`, `verify`, relatórios de pontos não pareados, falhos, abortados e operações do SVF rejeitadas.

## Resultados

Preencher com `formal/reports/status.rpt`:

| Item | Valor |
|---|---|
| Resultado do verify | |
| Pontos de comparação (passing / failing / aborted / unverified) | |
| Não pareados (ref / impl) | |
| Operações SVF rejeitadas | |

## O que pode aparecer

- Registradores sem reset (estado do AES, chaves) não atrapalham: o Formality compara a função, não o valor inicial.
- FFs que o DC apagou por serem constantes ou sem carga aparecem como não pareados, sem falha.
- Se tiver ponto abortado no datapath (S-box e MixColumns são XOR pesados), dá para rodar hierárquico ou
  aumentar o esforço (`set_app_var verification_effort_level high`).
