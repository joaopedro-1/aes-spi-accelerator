# Semana 6 — Memória e AES engine (minisoc_aes_top)

## O que foi feito

- `rtl/minisoc_mem/minisoc_memory.sv`: memória 1024 x 32, single-port, leitura síncrona.
- `rtl/minisoc_aes/minisoc_aes_top.sv`: engine multi-bloco com os 6 modos (ECB, CBC, PCBC, CFB, OFB, CTR).
- `tb/tb_minisoc_aes_top.sv` e alvo `make semana06`.

O roteiro pedia ECB/CBC/CTR nesta semana e PCBC/CFB/OFB na semana 10. Com o datapath pronto, os outros três
modos custam só alguns muxes de 128 bits, então entraram já e a semana 10 fica para revisão.

## minisoc_memory

- Um único array, um único porto. `sel_aes_i` (MEM_SEL_AES) escolhe quem dirige endereço, dado, write-enable e
  clock: `mem_clk` (interface externa) ou `sys_clk` (AES).
- Mux de clock simples. Só é seguro porque a troca acontece com os dois lados parados (Block Guide 7.2): o
  software só muda MEM_SEL_AES com o AES ocioso. Na síntese a memória vira caixa-preta (macro SRAM).
- Sem reset (7.3). Leitura com 1 ciclo de latência.

## minisoc_aes_top

FSM: `IDLE -> KEY -> (READ -> CRYPT -> WRITE) x N -> IDLE`

| Estado | Ciclos | O que faz |
|---|---|---|
| IDLE | - | No START captura MODE, DECRYPT, NUM_BLOCKS, IV e COUNTER. Config inválida: ERROR + DONE na hora |
| KEY | 12 | Expansão de chave (K0..K10), uma vez por operação |
| READ | 5 | Endereços `4*i + 0..3`, dado chega 1 ciclo depois e entra num shift de 128 bits |
| CRYPT | 12 | Pulso de start no dp e espera o `done_o` |
| WRITE | 4 | Escreve as 4 palavras no mesmo endereço (in-place) |

Cada bloco leva 21 ciclos, mais 12 da chave e 2 de START/DONE por operação: 4 blocos = 98 ciclos do START ao DONE (medido no TB), 256 blocos = 5390 ciclos.

Modos (`blk` = bloco lido, `ch` = registrador de chaining, começa no IV):

| Modo | Entrada do AES | Saída | Próximo `ch` | Usa decifra? |
|---|---|---|---|---|
| ECB | blk | AES(blk) | - | sim |
| CBC | enc: blk ^ ch, dec: blk | enc: E, dec: D ^ ch | enc: saída, dec: blk | sim |
| PCBC | igual ao CBC | igual ao CBC | blk ^ saída | sim |
| CFB | ch | blk ^ E(ch) | enc: saída, dec: blk | não |
| OFB | ch | blk ^ E(ch) | E(ch) | não |
| CTR | IV ^ {64'b0, ctr} | blk ^ E(...) | ctr + 1 | não |

CFB, OFB e CTR sempre cifram (a decifra é o mesmo XOR), por isso o `decrypt` do dp só liga em ECB/CBC/PCBC.

Status: BUSY durante a operação, DONE sticky até o próximo START aceito, ERROR para NUM_BLOCKS fora de 1..256
ou MODE 6/7 (a memória não é tocada), BLOCKS_DONE conta blocos escritos. START com BUSY é ignorado.

## Modelo de referência

`tb/ref/aes_ref.py`: AES-128 em Python puro (FIPS-197, sem biblioteca externa) e os 6 modos com o mesmo
comportamento do `minisoc_aes_top` (in-place, bloco a bloco, CTR = IV ^ {64'b0, contador}). Antes de gerar, ele se
confere contra os apêndices B e C.1 da FIPS-197 e os vetores F.2.1 (CBC) e F.5.1 (CTR) do NIST SP 800-38A.

`make vectors` gera `tb/vectors/aes_top.hex` (já versionado): 36 casos = 6 modos × cifra/decifra × 1, 2 e 256
blocos, com chave, IV e dados aleatórios (semente fixa 2026). O caso CTR de 256 blocos começa o contador em
2^64 − 100, então ele passa por 2^64 − 1 e volta a 0 no meio da operação.

Formato (uma palavra de 128 bits por linha, lido com `$readmemh`): cabeçalho `{modo, decrypt, n_blocos}`,
chave, IV, `{64'b0, contador}`, n blocos de entrada, n blocos esperados; termina com uma linha de zeros.

## Testbench

`tb_minisoc_aes_top` (AES + memória no mesmo clock). A memória é escrita pela porta externa, como um usuário
faria (o VCS não deixa o TB escrever direto no array, que já é escrito pelo `always_ff`), e lida por hierarquia.

- **Modelo de referência:** os 36 casos do `aes_top.hex`, conferindo os blocos e BLOCKS_DONE;
- **Vetores oficiais:** os 6 modos com o NIST SP 800-38A (F.1 ECB, F.2 CBC, F.3.13 CFB128, F.4 OFB, F.5 CTR,
  chave `2b7e1516...`), cifra e depois decifra in-place voltando ao texto claro. PCBC não tem vetor oficial;
- 256 blocos aleatórios em ECB e CBC, ida e volta;
- ERROR com NUM_BLOCKS = 0 e 257, MODE = 6 e 7 (memória intacta);
- DONE sticky, limpo no START, START com BUSY ignorado.

Comparação com `!==`, então X ou Z na saída também conta como erro. Resultado: TEST PASSED.
