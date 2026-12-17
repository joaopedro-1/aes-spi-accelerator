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

## Resultados (16/12, Formality X-2025.06-SP3)

**Verification SUCCEEDED**: o netlist do DC é equivalente ao RTL.

| Item | Valor |
|---|---|
| Pontos de comparação que passaram | 2.930 |
| Falhos / abortados / não verificados | 0 / 0 / 0 |
| Flip-flops (DFF) | 2.803 |
| Pinos de caixa-preta (BBPin) | 94 |
| Portas de saída | 33 |
| Não pareados | 0 |
| Operações SVF rejeitadas | 0 |

Os 94 pinos de caixa-preta são as entradas do PLL e da memória: o Formality provou que tudo o que chega nelas
(endereço, dado, write-enable, enable e divisor do PLL) é igual nos dois lados.

## Problema encontrado e corrigido

Na primeira rodada o `set_top` falhou com `FMR_ELAB-147`: o `minisoc_aes_key_exp` lia `rk_q[cnt_q]`, com
`cnt_q` de 4 bits (0..15) num array de 11 posições. Na simulação isso nunca acontece (o contador para em 9), mas o
Formality não aceita a ambiguidade, porque o valor fora do array não é definido e o RTL e o netlist poderiam
diferir. Correção no RTL: a última chave calculada fica num registrador próprio (`last_q`) e o array só é
acessado com índices constantes. Os testbenches das semanas 4 a 7 continuaram passando.

O `make fm` também passou a sair com erro quando o Formality falha (antes imprimia `TUDO OK` de qualquer jeito).

## Exercício de diagnóstico

`make fm-diag` (depois do `make syn`) repete o fluxo com um erro de propósito no RTL de referência: uma cópia do
`minisoc_aes_top` em `formal/diag/` em que o contador do CTR soma 2 em vez de 1. O netlist continua o da
síntese correta. Script `formal/run_fm_diag.tcl`, relatórios em `formal/reports/diag/`.

Esperado: `Verification FAILED`, com os flip-flops `u_aes/ctr_q_reg[*]` como pontos falhos (o bit 0 deixa de
mudar e os outros recebem outra soma). O `analyze_points -failing` aponta a lógica do incremento como causa.

Resultado (17/12, `formal/reports/diag/`):

| Item | Valor |
|---|---|
| Resultado | `Verification FAILED`, como esperado (`make fm-diag` sai com 0) |
| Pontos | 614 passando, 20 falhos, 2296 não verificados |
| Quais registradores | `u_aes/ctr_q_reg_0_` a `ctr_q_reg_19_` (todos DFF do contador do CTR) |
| Causa apontada pelo `analyze_points` | entrada `ctr_q_reg_0_`: alimenta os 20 pontos falhos e nenhum que passa |

Os 2296 não verificados não são outro problema: o Formality para depois de achar 20 pontos falhos (limite
padrão `verification_failing_point_limit`) e deixa o resto sem verificar. Os 20 que ele achou são todos do `ctr_q`,
que é exatamente onde o erro foi colocado. Com o RTL correto, o mesmo fluxo dá `SUCCEEDED` com 2930 pontos.
