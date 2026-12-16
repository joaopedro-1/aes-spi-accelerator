`timescale 1ns/1ps
// TB semana 7: minisoc_top completo, so pelas interfaces de topo (SPI + MEMORY DATA).
// Segue o modelo de programacao do Block Guide (secao 9), passos 1 a 14:
// - CBC cifra (NIST SP 800-38A F.2.1) com PLL /8, depois decifra com /2
// - CTR cifra (F.5.1) com PLL /1, 256 blocos ECB ida e volta com /4
// - ERROR pelo SPI (NUM_BLOCKS = 0) e VERSION
module tb_minisoc_top;

  localparam real TCLK  = 0.5;   // clk 2 GHz
  localparam real TSCLK = 40.0;  // spi_sclk 25 MHz
  localparam real TMEM  = 5.0;   // mem_clk 200 MHz

  logic clk = 0, rst_n = 0;
  logic sclk = 0, cs_n = 1, mosi = 0, miso;
  logic mem_clk = 0, mem_we = 0;
  logic [9:0]  mem_addr = '0;
  logic [31:0] mem_wdata = '0, mem_rdata;
  int errors = 0;

  always #(TCLK/2) clk = ~clk;
  always #(TMEM/2) mem_clk = ~mem_clk;

  minisoc_top dut (
    .clk(clk), .rst_n(rst_n),
    .spi_sclk(sclk), .spi_cs_n(cs_n), .spi_mosi(mosi), .spi_miso(miso),
    .mem_clk(mem_clk), .mem_i_data(mem_wdata), .mem_i_wr_en(mem_we),
    .mem_i_addr(mem_addr), .mem_o_data(mem_rdata)
  );

  // ---------------- SPI (modo 0) ----------------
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
    spi_frame({1'b1, 6'h3F, 1'b0, 32'h0}, rx);
    data = rx[31:0];
  endtask

  // ---------------- MEMORY DATA ----------------
  task automatic mem_write_blk(int b, logic [127:0] v);
    for (int w = 0; w < 4; w++) begin
      @(negedge mem_clk);
      mem_we = 1; mem_addr = 10'(4*b + w); mem_wdata = v[127 - 32*w -: 32];
    end
    @(negedge mem_clk) mem_we = 0;
  endtask

  task automatic mem_read_blk(int b, output logic [127:0] v);
    for (int w = 0; w < 4; w++) begin
      @(negedge mem_clk) mem_addr = 10'(4*b + w);
      @(posedge mem_clk) #0.1 v[127 - 32*w -: 32] = mem_rdata;
    end
  endtask

  task automatic check(string what, logic [127:0] got, logic [127:0] exp);
    if (got !== exp) begin
      $display("ERRO %s: %h (esperado %h)", what, got, exp);
      errors++;
    end
  endtask

  // passos 3 a 13
  task automatic run(logic [127:0] key, logic [127:0] iv, logic [63:0] ctr, int n,
                     logic [2:0] mode, logic dec, logic [1:0] div, output logic [31:0] st);
    logic [31:0] r;
    int polls = 0;
    for (int i = 0; i < 4; i++) spi_write(6'(i),     key[127 - 32*i -: 32]);
    for (int i = 0; i < 4; i++) spi_write(6'(4 + i), iv[127 - 32*i -: 32]);
    spi_write(6'h08, ctr[63:32]);
    spi_write(6'h09, ctr[31:0]);
    spi_write(6'h0A, n);
    spi_write(6'h0B, {27'b0, mode, dec, 1'b0});
    spi_write(6'h0E, {28'b0, div, 2'b10});          // PLL_ENABLE
    do spi_read(6'h0F, r); while (!r[0]);           // PLL_LOCKED
    spi_write(6'h0E, {28'b0, div, 2'b11});          // MEM_SEL_AES = 1
    spi_write(6'h0B, {27'b0, mode, dec, 1'b1});     // START
    do begin
      spi_read(6'h0C, st);
      polls++;
    end while (!st[1] && polls < 2000);             // DONE
    spi_write(6'h0E, {28'b0, div, 2'b00});          // memoria de volta, PLL desligado
  endtask

  localparam logic [127:0] K  = 128'h2b7e151628aed2a6abf7158809cf4f3c;
  localparam logic [127:0] IV = 128'h000102030405060708090a0b0c0d0e0f;
  localparam logic [127:0] PT [4] = '{128'h6bc1bee22e409f96e93d7e117393172a, 128'hae2d8a571e03ac9c9eb76fac45af8e51,
                                      128'h30c81c46a35ce411e5fbc1191a0a52ef, 128'hf69f2445df4f9b17ad2b417be66c3710};
  localparam logic [127:0] CBC [4] = '{128'h7649abac8119b246cee98e9b12e9197d, 128'h5086cb9b507219ee95db113a917678b2,
                                       128'h73bed6b8e3c1743b7116e69e22229516, 128'h3ff1caa1681fac09120eca307586e1a7};
  localparam logic [127:0] CTR [4] = '{128'h874d6191b620e3261bef6864990db6ce, 128'h9806f66b7970fdff8617187bb9fffdff,
                                       128'h5ae4df3edbd5d35e5b4f09020db03eab, 128'h1e031dda2fbe03d1792170a0f3009cee};

  initial begin
    logic [31:0]  st;
    logic [127:0] v, orig [256];

    repeat (4) @(posedge clk);
    rst_n = 1;

    spi_read(6'h0D, st);
    check("VERSION", st, 32'h0001_0000);

    // passos 1-2: memoria com a interface externa
    spi_write(6'h0E, 32'h0);
    for (int b = 0; b < 4; b++) mem_write_blk(b, PT[b]);

    // CBC cifra em /8
    run(K, IV, 64'h0, 4, 3'd1, 1'b0, 2'd3, st);
    check("CBC status", st, {20'b0, 9'd4, 3'b010});
    for (int b = 0; b < 4; b++) begin
      mem_read_blk(b, v);
      check($sformatf("CBC cifra bloco %0d", b), v, CBC[b]);
    end
    // CBC decifra em /2
    run(K, IV, 64'h0, 4, 3'd1, 1'b1, 2'd1, st);
    for (int b = 0; b < 4; b++) begin
      mem_read_blk(b, v);
      check($sformatf("CBC decifra bloco %0d", b), v, PT[b]);
    end
    $display("CBC ok");

    // CTR em /1
    run(K, 128'hf0f1f2f3f4f5f6f7_0000000000000000, 64'hf8f9fafbfcfdfeff, 4, 3'd5, 1'b0, 2'd0, st);
    for (int b = 0; b < 4; b++) begin
      mem_read_blk(b, v);
      check($sformatf("CTR bloco %0d", b), v, CTR[b]);
    end
    $display("CTR ok");

    // 256 blocos ECB em /4
    for (int b = 0; b < 256; b++) begin
      orig[b] = {$urandom, $urandom, $urandom, $urandom};
      mem_write_blk(b, orig[b]);
    end
    run(K, IV, 64'h0, 256, 3'd0, 1'b0, 2'd2, st);
    check("ECB 256 status", st, {20'b0, 9'd256, 3'b010});
    run(K, IV, 64'h0, 256, 3'd0, 1'b1, 2'd2, st);
    for (int b = 0; b < 256; b++) begin
      mem_read_blk(b, v);
      check($sformatf("ECB 256 bloco %0d", b), v, orig[b]);
    end
    $display("ECB 256 blocos ok");

    // ERROR
    run(K, IV, 64'h0, 0, 3'd0, 1'b0, 2'd0, st);
    check("ERROR NUM_BLOCKS=0", st[2:0], 3'b110);

    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED: %0d erros", errors);
    $finish;
  end

  initial begin
    #20ms;
    $display("TEST FAILED: timeout");
    $finish;
  end

endmodule
