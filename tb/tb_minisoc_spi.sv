`timescale 1ns/1ps
// TB semana 5: minisoc_spi + minisoc_pll_mock.
// - escreve e le todos os registradores R/W pelo SPI (e confere as saidas cfg_*)
// - escrita em registrador R nao muda nada, endereco livre le 0
// - com BUSY = 1 a configuracao (0x00-0x0B) nao muda
// - START gera 1 pulso e le 0
// - passos 8 e 9 do Block Guide: PLL_DIV_SEL + PLL_ENABLE e polling ate PLL_LOCKED,
//   nos 4 divisores, medindo o periodo do sys_clk
module tb_minisoc_spi;

  localparam real TCLK  = 0.5;   // clk 2 GHz
  localparam real TSCLK = 40.0;  // spi_sclk 25 MHz

  logic clk = 0, rst_n = 0;
  logic sclk = 0, cs_n = 1, mosi = 0, miso;
  logic [127:0] key, iv;
  logic [63:0]  counter;
  logic [31:0]  num_blocks;
  logic [2:0]   mode;
  logic         decrypt, start, mem_sel, pll_en, locked, sys_clk;
  logic [1:0]   div_sel;
  logic         busy = 0, done = 0, err = 0;
  logic [8:0]   blocks_done = '0;
  int errors = 0, starts = 0;

  always #(TCLK/2) clk = ~clk;

  minisoc_spi dut (
    .clk(clk), .rst_n(rst_n),
    .spi_sclk(sclk), .spi_cs_n(cs_n), .spi_mosi(mosi), .spi_miso(miso),
    .cfg_key_o(key), .cfg_iv_o(iv), .cfg_counter_o(counter), .cfg_num_blocks_o(num_blocks),
    .cfg_mode_o(mode), .cfg_decrypt_o(decrypt), .aes_start_o(start),
    .aes_busy_i(busy), .aes_done_i(done), .aes_error_i(err), .aes_blocks_done_i(blocks_done),
    .mem_sel_aes_o(mem_sel), .pll_enable_o(pll_en), .pll_div_sel_o(div_sel),
    .pll_locked_i(locked)
  );

  minisoc_pll_mock u_pll (
    .clk(clk), .rst_n(rst_n), .enable_i(pll_en), .div_sel_i(div_sel),
    .sys_clk_o(sys_clk), .locked_o(locked)
  );

  int sys_edges = 0;
  always @(posedge clk) if (start) starts++;
  always @(posedge sys_clk) sys_edges++;

  // mestre SPI modo 0: muda MOSI com sclk baixo, le MISO na subida
  task automatic spi_frame(input logic [39:0] tx, output logic [39:0] rx);
    cs_n = 0;
    #(TSCLK/2);
    for (int i = 39; i >= 0; i--) begin
      mosi = tx[i];
      #(TSCLK/2) sclk = 1;
      rx[i] = miso;
      #(TSCLK/2) sclk = 0;
    end
    #(TSCLK/2) cs_n = 1;
    #(TSCLK);
  endtask

  task automatic spi_write(logic [5:0] addr, logic [31:0] data);
    logic [39:0] rx;
    spi_frame({1'b0, addr, 1'b0, data}, rx);
  endtask

  task automatic spi_read(logic [5:0] addr, output logic [31:0] data);
    logic [39:0] rx;
    spi_frame({1'b1, addr, 1'b0, 32'h0}, rx);
    spi_frame({1'b1, 6'h3F, 1'b0, 32'h0}, rx);   // fase de retorno (NOP)
    if (rx[39:32] !== 8'h00) begin
      $display("ERRO MISO: bits 39:32 = %h", rx[39:32]);
      errors++;
    end
    data = rx[31:0];
  endtask

  task automatic check(string what, logic [127:0] got, logic [127:0] exp);
    if (got !== exp) begin
      $display("ERRO %s: %h (esperado %h)", what, got, exp);
      errors++;
    end
  endtask

  task automatic check_reg(logic [5:0] addr, logic [31:0] exp);
    logic [31:0] d;
    spi_read(addr, d);
    check($sformatf("reg 0x%02h", addr), {96'b0, d}, {96'b0, exp});
  endtask

  // registradores R/W e a mascara do que volta na leitura
  logic [5:0]  rw_addr [12] = '{6'h00, 6'h01, 6'h02, 6'h03, 6'h04, 6'h05, 6'h06, 6'h07,
                                6'h08, 6'h09, 6'h0A, 6'h0B};
  logic [31:0] rw_mask [12] = '{default: 32'hFFFF_FFFF};
  logic [31:0] wr_val  [12];

  task automatic test_rw(int pass);
    rw_mask[11] = 32'h0000_001E;   // AES_CONTROL: MODE e DECRYPT (START le 0)
    for (int i = 0; i < 12; i++) begin
      wr_val[i] = $urandom();
      if (i == 11) wr_val[i][0] = 1'b0;   // START testado a parte
      spi_write(rw_addr[i], wr_val[i]);
    end
    for (int i = 0; i < 12; i++) check_reg(rw_addr[i], wr_val[i] & rw_mask[i]);

    check($sformatf("cfg_key (%0d)", pass), key, {wr_val[0], wr_val[1], wr_val[2], wr_val[3]});
    check($sformatf("cfg_iv (%0d)", pass),  iv,  {wr_val[4], wr_val[5], wr_val[6], wr_val[7]});
    check($sformatf("cfg_counter (%0d)", pass), {64'b0, counter}, {64'b0, wr_val[8], wr_val[9]});
    check("cfg_num_blocks", {96'b0, num_blocks}, {96'b0, wr_val[10]});
    check("cfg_mode/decrypt", {124'b0, mode, decrypt}, {124'b0, wr_val[11][4:1]});
  endtask

  // sobe o PLL num divisor e confere lock e periodo
  task automatic test_pll(logic [1:0] dsel);
    logic [31:0] st;
    int polls = 0, edges = 0;
    realtime t0, t1, exp_per;

    spi_write(6'h0E, {28'b0, dsel, 2'b00});      // passo 8: divisor com PLL desligado
    edges = sys_edges;
    #(4 * TSCLK);
    edges = sys_edges - edges;
    if (edges != 0 || locked) begin
      $display("ERRO PLL desligado: %0d bordas, locked=%b", edges, locked);
      errors++;
    end

    spi_write(6'h0E, {28'b0, dsel, 2'b10});      // PLL_ENABLE = 1
    do begin                                     // passo 9: le SYSTEM_STATUS
      spi_read(6'h0F, st);
      polls++;
    end while (!st[0] && polls < 20);
    check($sformatf("PLL_LOCKED div %0d", dsel), {127'b0, st[0]}, 128'd1);

    exp_per = TCLK * (1 << dsel);
    @(posedge sys_clk) t0 = $realtime;
    @(posedge sys_clk) t1 = $realtime;
    if (t1 - t0 != exp_per) begin
      $display("ERRO periodo sys_clk /%0d: %0.3f ns (esperado %0.3f)", 1 << dsel, t1 - t0, exp_per);
      errors++;
    end
    $display("PLL /%0d: locked depois de %0d leituras, periodo %0.3f ns", 1 << dsel, polls, t1 - t0);

    spi_write(6'h0E, {28'b0, dsel, 2'b00});      // desliga para o proximo
    check_reg(6'h0F, 32'h0);
  endtask

  initial begin
    repeat (4) @(posedge clk);
    rst_n = 1;
    repeat (4) @(posedge clk);

    // valores de reset
    for (int a = 0; a <= 'h0F; a++)
      check_reg(a[5:0], (a == 'h0D) ? 32'h0001_0000 : 32'h0);

    // R/W: duas passadas com valores aleatorios
    test_rw(0);
    test_rw(1);

    // escrita em R nao muda nada
    busy = 1; err = 1; blocks_done = 9'h1A5;
    spi_write(6'h0C, 32'hFFFF_FFFF);
    spi_write(6'h0D, 32'hFFFF_FFFF);
    spi_write(6'h0F, 32'hFFFF_FFFF);
    check_reg(6'h0C, {20'b0, 9'h1A5, 1'b1, 1'b0, 1'b1});
    check_reg(6'h0D, 32'h0001_0000);
    check_reg(6'h0F, 32'h0);
    // com BUSY a configuracao fica travada (KEY0..AES_CONTROL), SYSTEM_CONTROL nao
    starts = 0;
    spi_write(6'h00, ~wr_val[0]);
    spi_write(6'h0A, ~wr_val[10]);
    spi_write(6'h0B, 32'h0000_0001);
    check_reg(6'h00, wr_val[0]);
    check_reg(6'h0A, wr_val[10]);
    check("START com BUSY", 128'(starts), 128'd0);
    busy = 0; err = 0; done = 1; blocks_done = 9'h100;
    check_reg(6'h0C, {20'b0, 9'h100, 1'b0, 1'b1, 1'b0});

    // endereco livre e NOP: escrita ignorada, leitura 0, R/W intactos
    spi_write(6'h10, 32'hDEAD_BEEF);
    spi_write(6'h3F, 32'hDEAD_BEEF);
    check_reg(6'h10, 32'h0);
    check_reg(6'h00, wr_val[0]);

    // START: 1 pulso por escrita, le 0, MODE/DECRYPT ficam
    starts = 0;
    spi_write(6'h0B, {27'b0, 3'b101, 1'b1, 1'b1});
    spi_write(6'h0B, {27'b0, 3'b101, 1'b1, 1'b1});
    repeat (4) @(posedge clk);
    check("pulsos de START", 128'(starts), 128'd2);
    check_reg(6'h0B, {27'b0, 3'b101, 1'b1, 1'b0});

    // SYSTEM_CONTROL: MEM_SEL_AES
    spi_write(6'h0E, 32'h1);
    check("mem_sel_aes", {127'b0, mem_sel}, 128'd1);
    check_reg(6'h0E, 32'h1);

    // PLL nos 4 divisores
    for (int d = 0; d < 4; d++) test_pll(d[1:0]);

    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED: %0d erros", errors);
    $finish;
  end

  initial begin
    #5ms;
    $display("TEST FAILED: timeout");
    $finish;
  end

endmodule
