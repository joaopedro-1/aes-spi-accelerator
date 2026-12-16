`timescale 1ns/1ps
// Topo do MiniSoC AES (Block Guide secoes 2, 3 e 10): SPI + PLL mock + AES + memoria.
// Dominios: clk (SPI/registradores/PLL), sys_clk (AES), spi_sclk e mem_clk.
// clk -> sys_clk: START por toggle; a configuracao e quase-estatica (o software nao
//                 mexe nela com o AES ocupado) e o AES captura no START.
// sys_clk -> clk: BUSY/DONE/ERROR com 2 FFs, BLOCKS_DONE em Gray (so anda de 1 em 1).
module minisoc_top (
  input  logic        clk,
  input  logic        rst_n,
  // SPI
  input  logic        spi_sclk,
  input  logic        spi_cs_n,
  input  logic        spi_mosi,
  output logic        spi_miso,
  // MEMORY DATA
  input  logic        mem_clk,
  input  logic [31:0] mem_i_data,
  input  logic        mem_i_wr_en,
  input  logic [9:0]  mem_i_addr,
  output logic [31:0] mem_o_data
);

  logic [127:0] key, iv;
  logic [63:0]  counter;
  logic [31:0]  num_blocks;
  logic [2:0]   mode;
  logic         decrypt, start, mem_sel_aes, pll_en, pll_locked, sys_clk;
  logic [1:0]   pll_div;
  logic         busy_s, done_s, err_s;     // ja no dominio clk
  logic [8:0]   blocks_s;

  minisoc_spi u_spi (
    .clk(clk), .rst_n(rst_n),
    .spi_sclk(spi_sclk), .spi_cs_n(spi_cs_n), .spi_mosi(spi_mosi), .spi_miso(spi_miso),
    .cfg_key_o(key), .cfg_iv_o(iv), .cfg_counter_o(counter), .cfg_num_blocks_o(num_blocks),
    .cfg_mode_o(mode), .cfg_decrypt_o(decrypt), .aes_start_o(start),
    .aes_busy_i(busy_s), .aes_done_i(done_s), .aes_error_i(err_s), .aes_blocks_done_i(blocks_s),
    .mem_sel_aes_o(mem_sel_aes), .pll_enable_o(pll_en), .pll_div_sel_o(pll_div),
    .pll_locked_i(pll_locked)
  );

  minisoc_pll_mock u_pll (
    .clk(clk), .rst_n(rst_n), .enable_i(pll_en), .div_sel_i(pll_div),
    .sys_clk_o(sys_clk), .locked_o(pll_locked)
  );

  // ---------------- reset do sys_clk (secao 4.2) ----------------
  // Entra assincrono (rst_n ou PLL fora do lock) e so sai depois de 4 bordas de sys_clk.
  logic       sys_arst_n, sys_rst_n;
  logic [3:0] sys_rst_q;

  assign sys_arst_n = rst_n & pll_locked;

  always_ff @(posedge sys_clk or negedge sys_arst_n) begin
    if (!sys_arst_n) sys_rst_q <= '0;
    else             sys_rst_q <= {sys_rst_q[2:0], 1'b1};
  end
  assign sys_rst_n = sys_rst_q[3];

  // ---------------- START: clk -> sys_clk ----------------
  // Toggle so anda com o PLL em lock. Sem lock ele volta a 0, junto com o sincronizador
  // (que esta em reset), assim a saida do reset nunca ve uma borda falsa.
  // START sem lock e descartado: o modelo de programacao pede o lock antes (passo 9).
  logic       start_tgl_q, aes_start;
  logic [2:0] start_sync_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)          start_tgl_q <= 1'b0;
    else if (!pll_locked) start_tgl_q <= 1'b0;
    else if (start)      start_tgl_q <= ~start_tgl_q;
  end

  always_ff @(posedge sys_clk or negedge sys_rst_n) begin
    if (!sys_rst_n) start_sync_q <= '0;
    else            start_sync_q <= {start_sync_q[1:0], start_tgl_q};
  end
  assign aes_start = start_sync_q[2] ^ start_sync_q[1];

  // ---------------- AES + memoria ----------------
  logic        busy, done, err, aes_we;
  logic [8:0]  blocks;
  logic [9:0]  aes_addr;
  logic [31:0] aes_wdata, aes_rdata;

  minisoc_aes_top u_aes (
    .clk(sys_clk), .rst_n(sys_rst_n),
    .start_i(aes_start), .key_i(key), .iv_i(iv), .counter_i(counter),
    .num_blocks_i(num_blocks), .mode_i(mode), .decrypt_i(decrypt),
    .busy_o(busy), .done_o(done), .error_o(err), .blocks_done_o(blocks),
    .mem_wr_en_o(aes_we), .mem_addr_o(aes_addr), .mem_data_o(aes_wdata), .mem_data_i(aes_rdata)
  );

  minisoc_memory u_mem (
    .sel_aes_i(mem_sel_aes),
    .mem_clk(mem_clk), .mem_wr_en_i(mem_i_wr_en), .mem_addr_i(mem_i_addr),
    .mem_data_i(mem_i_data), .mem_data_o(mem_o_data),
    .aes_clk(sys_clk), .aes_wr_en_i(aes_we), .aes_addr_i(aes_addr),
    .aes_data_i(aes_wdata), .aes_data_o(aes_rdata)
  );

  // ---------------- status: sys_clk -> clk ----------------
  logic [8:0] blocks_gray_q;
  logic [8:0] gray_sync_q [2];
  logic [2:0] flag_sync_q [2];

  always_ff @(posedge sys_clk or negedge sys_rst_n) begin
    if (!sys_rst_n) blocks_gray_q <= '0;
    else            blocks_gray_q <= blocks ^ (blocks >> 1);
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      gray_sync_q <= '{default: '0};
      flag_sync_q <= '{default: '0};
    end else begin
      gray_sync_q <= '{gray_sync_q[0], blocks_gray_q};
      flag_sync_q <= '{flag_sync_q[0], {busy, done, err}};
    end
  end

  assign {busy_s, done_s, err_s} = flag_sync_q[1];

  for (genvar i = 0; i < 9; i++) begin : gen_gray2bin
    assign blocks_s[i] = ^gray_sync_q[1][8:i];
  end

endmodule
