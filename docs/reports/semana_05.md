# Semana 5 — SPI front-end e PLL mock (entrega 20/11)

## O que foi feito

- `rtl/minisoc_spi/minisoc_spi.sv`: SPI slave + banco de registradores (Block Guide seções 5 e 6).
- `rtl/minisoc_pll/minisoc_pll_mock.sv`: modelo do PLL (seção 4.1).
- `tb/tb_minisoc_spi.sv`: TB dirigido com os dois módulos ligados.
- Alvo `make semana05` no Makefile.

## minisoc_spi

Frame de 40 bits, modo 0, MSB primeiro:

```
 39    38:33    32    31:0
 RWb | ADDR  | RSV | DATA
```

- Domínio `spi_sclk`: shift register e contador de bits, limpos pelo `cs_n = 1` (todo frame começa do zero).
  No 40º bit o frame vai para `frame_q` e `frame_tgl_q` inverte. Esses dois só têm o `rst_n`, senão o `cs_n`
  apagaria o toggle.
- CDC para o `clk` (seção 5.3): o toggle passa por 2 FFs e um 3º FF + XOR gera o pulso `frame_vld`. O `frame_q`
  não é sincronizado, ele fica parado até o próximo frame (40 bordas de `spi_sclk` = 1,6 µs a 25 MHz), muito
  mais que os ~3 ciclos de `clk` do sincronizador.
- Escrita: um frame. Leitura: dois frames. O 1º (RWb = 1) carrega `rdata_q` com o registrador. No 2º
  (endereço NOP `0x3F`) o MISO devolve `{8'h00, rdata_q}`, então o dado chega no lugar do campo DATA.
- MISO muda na descida. O bit 39 da resposta é sempre 0, então o reset do `miso_q` em 0 já deixa o primeiro bit
  pronto antes da primeira subida.

Registradores:

| Addr | Nome | Acesso | Leitura |
|---|---|---|---|
| 0x00-0x03 | KEY0-3 | R/W | 32 bits |
| 0x04-0x07 | IV0-3 | R/W | 32 bits |
| 0x08-0x09 | COUNTER_HI/LO | R/W | 32 bits |
| 0x0A | NUM_BLOCKS | R/W | 32 bits (guardo tudo para o AES poder dar ERROR em valor > 256) |
| 0x0B | AES_CONTROL | R/W | `[4:2]` MODE, `[1]` DECRYPT, START lê 0 (pulso de 1 ciclo em `aes_start_o`) |
| 0x0C | AES_STATUS | R | `[11:3]` BLOCKS_DONE, `[2]` ERROR, `[1]` DONE, `[0]` BUSY |
| 0x0D | VERSION | R | `0x0001_0000` (v1.0.0) |
| 0x0E | SYSTEM_CONTROL | R/W | `[3:2]` PLL_DIV_SEL, `[1]` PLL_ENABLE, `[0]` MEM_SEL_AES |
| 0x0F | SYSTEM_STATUS | R | `[0]` PLL_LOCKED |

Escrita em registrador R, em NOP ou em endereço livre é ignorada. Endereço livre lê 0.

## minisoc_pll_mock

- `enable_i = 0`: `locked_o = 0` e `sys_clk_o` parado em 0.
- Na subida do enable sorteia o tempo de lock com um LFSR de 8 bits: `LOCK_MIN + 0..8160` ciclos de `clk`
  (2 a 6 µs em 2 GHz). Depois sobe `locked_o` e libera o clock.
- Divisor: contador de 3 bits, `/2 /4 /8` = bits 0, 1 e 2. `/1` é o próprio `clk`.
- O clock sai por um AND com um gate atualizado na descida do `clk`, assim não tem pulso cortado quando o lock sobe.
- O `PLL_DIV_SEL` só é amostrado com o PLL fora do lock. Para trocar o divisor: PLL_ENABLE = 0, troca, PLL_ENABLE = 1.

É modelo de integração (LIM-PLL-01), não vai para a síntese como PLL.

## Testbench

`tb_minisoc_spi` (clk 2 GHz, spi_sclk 25 MHz):
- valores de reset dos 16 registradores;
- 2 passadas de escrita e leitura com valores aleatórios em todos os R/W, conferindo também `cfg_key_o`,
  `cfg_iv_o`, `cfg_counter_o`, `cfg_num_blocks_o`, `cfg_mode_o` e `cfg_decrypt_o`;
- escrita em AES_STATUS, VERSION e SYSTEM_STATUS não muda nada; AES_STATUS mostra as entradas do AES;
- escrita em 0x10 e em 0x3F ignorada;
- START: 2 escritas geram 2 pulsos e o bit lê 0;
- passos 8 e 9 do modelo de programação nos 4 divisores: escreve PLL_DIV_SEL, confere que o `sys_clk` fica
  parado, liga PLL_ENABLE, lê SYSTEM_STATUS até PLL_LOCKED = 1 e mede o período do `sys_clk`
  (0,5 / 1 / 2 / 4 ns).

Para ver se o TB pega erro, adiantei o MISO em 1 bit (`tx_word[38 - bit_cnt]`): 47 erros.

## Lint

| Ferramenta | Resultado |
|---|---|
| Verilator 5.020 `-Wall` | limpo nos dois módulos |
| VCS `+lint=all` | |

Avisos esperados e justificativa:

| Aviso | Onde | Justificativa |
|---|---|---|
| `spi_cs_n` como reset assíncrono | shift/contador/MISO | O frame só vale com `cs_n = 0` e o mestre tem que dar tempo entre `cs_n` e a 1ª borda de `spi_sclk`. |
| `frame_q` e `rdata_q` cruzam domínio sem sincronizador | `spi_sclk` <-> `clk` | Quase-estáticos: só mudam com o toggle e ficam parados por um frame inteiro. |
| Clock gerado por lógica (AND) | `minisoc_pll_mock` | É o modelo do PLL. O gate é atualizado na descida para não ter glitch. |
| Entradas de status do AES | `aes_*_i` | Vão vir do `sys_clk`. A sincronização (2 FFs) entra no `minisoc_top` na semana 6. |

## Resultados

| Etapa | Ferramenta | Resultado |
|---|---|---|
| lint | Verilator 5.020 `-Wall` | limpo |
| simulação | Verilator 5.020 | TEST PASSED |
| `make semana05` | VCS | |

## Pendências para a semana 6

- Levar o `aes_start_o` para o `sys_clk` (toggle + 2 FFs) e sincronizar BUSY/DONE/ERROR de volta.
- Decidir se escrita com BUSY = 1 deve ser ignorada (o Block Guide não fala). Vou abrir issue para o instrutor
  junto com a posição do dado no MISO na fase de retorno.
