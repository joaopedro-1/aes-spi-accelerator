# Semana 7 — Integração no minisoc_top (rtl-v1.0)

## O que foi feito

- `rtl/minisoc_top.sv`: liga SPI, PLL mock, AES e memória e expõe só CLK, RESET, SPI e MEMORY DATA (seção 3).
- `tb/tb_minisoc_top.sv` e alvo `make semana07`.
- Tag `rtl-v1.0` para o verificador parceiro.

## Domínios de clock

| Clock | Origem | Quem usa |
|---|---|---|
| `clk` 2 GHz | porta | SPI (banco de registradores), PLL mock |
| `sys_clk` | PLL (/1, /2, /4, /8) | AES, memória quando MEM_SEL_AES = 1 |
| `spi_sclk` 25 MHz | porta | shift register do SPI |
| `mem_clk` 200 MHz | porta | memória quando MEM_SEL_AES = 0 |

## Travessias (CDC)

| Sinal | De → para | Como |
|---|---|---|
| frame SPI | spi_sclk → clk | toggle + 2 FFs (semana 5) |
| START | clk → sys_clk | toggle + 2 FFs + XOR (pulso de 1 ciclo) |
| KEY, IV, COUNTER, MODE... | clk → sys_clk | quase-estáticos: o AES captura no START e o banco ignora escrita em 0x00-0x0B com BUSY = 1 |
| BUSY, DONE, ERROR | sys_clk → clk | 2 FFs (são níveis, DONE é sticky) |
| BLOCKS_DONE (9 bits) | sys_clk → clk | Gray registrado no sys_clk, 2 FFs, volta para binário no clk |
| MEM_SEL_AES | clk → memória | quase-estático: só muda com tudo parado (seção 7.2) |
| dados da memória | mem_clk ↔ sys_clk | sem travessia direta: um porto só, com um dono por vez. O que um lado escreve, o outro só lê depois da troca de MEM_SEL_AES, com os dois clocks parados naquele porto |

O contador só anda de 1 em 1, então só um bit muda por vez em Gray. A única exceção é a volta para 0 no START
(dois bits podem mudar juntos); nessa hora o software está esperando DONE, então uma leitura errada de
BLOCKS_DONE durante 2 ciclos não tem efeito.

## Reset do sys_clk (seção 4.2)

`sys_arst_n = rst_n & pll_locked`. Entra assíncrono (o `sys_clk` pode estar parado) e sai síncrono, depois de
4 bordas de `sys_clk` (reset synchronizer). Assim o AES só sai do reset com o clock já liberado.

O toggle do START volta para 0 quando o PLL perde o lock, junto com o sincronizador que está em reset. Sem isso,
desligar e religar o PLL com o toggle em 1 geraria um START falso na saída do reset. START sem lock é descartado
(o modelo de programação pede o lock antes, passo 9).

## Testbench

`tb_minisoc_top` só usa as portas de topo e segue os passos 1 a 14 da seção 9:

- CBC cifra (NIST F.2.1) com PLL /8, decifra com /2;
- CTR (F.5.1) com /1;
- 256 blocos ECB ida e volta com /4, escritos e lidos pela MEMORY DATA a 200 MHz;
- AES_STATUS: BLOCKS_DONE = 4 e 256, DONE = 1, ERROR = 0; ERROR com NUM_BLOCKS = 0;
- VERSION.

Resultado: TEST PASSED.
