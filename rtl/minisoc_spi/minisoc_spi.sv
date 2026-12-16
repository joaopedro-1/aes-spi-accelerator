`timescale 1ns/1ps
// Front-end SPI + banco de registradores (Block Guide secoes 5 e 6).
// SPI modo 0, MSB primeiro, frame de 40 bits: RWb | ADDR[5:0] | RSV | DATA[31:0].
// A recepcao roda no spi_sclk e o banco no clk (always-on). O frame completo passa
// de dominio por toggle: o frame fica parado em frame_q e so o toggle e sincronizado.
// Leitura em 2 frames: o 1o (RWb=1) escolhe o endereco, no 2o (NOP 0x3F) o MISO
// devolve {8'h00, dado}, ou seja o dado sai alinhado com o campo DATA.
module minisoc_spi #(
  parameter logic [31:0] VERSION = 32'h0001_0000  // v1.0.0
) (
  input  logic         clk,
  input  logic         rst_n,
  // SPI
  input  logic         spi_sclk,
  input  logic         spi_cs_n,
  input  logic         spi_mosi,
  output logic         spi_miso,
  // configuracao para o AES
  output logic [127:0] cfg_key_o,
  output logic [127:0] cfg_iv_o,
  output logic [63:0]  cfg_counter_o,
  output logic [31:0]  cfg_num_blocks_o,
  output logic [2:0]   cfg_mode_o,
  output logic         cfg_decrypt_o,
  output logic         aes_start_o,      // pulso de 1 ciclo de clk
  // status do AES
  input  logic         aes_busy_i,
  input  logic         aes_done_i,
  input  logic         aes_error_i,
  input  logic [8:0]   aes_blocks_done_i,
  // sistema
  output logic         mem_sel_aes_o,
  output logic         pll_enable_o,
  output logic [1:0]   pll_div_sel_o,
  input  logic         pll_locked_i
);

  localparam logic [5:0] CNT_HI      = 6'h08, CNT_LO     = 6'h09, NUM_BLOCKS  = 6'h0A,
                         AES_CONTROL = 6'h0B, AES_STATUS = 6'h0C, VERSION_A   = 6'h0D,
                         SYS_CONTROL = 6'h0E, SYS_STATUS = 6'h0F, NOP         = 6'h3F;

  // ---------------- dominio spi_sclk ----------------
  logic [38:0] shift_q;
  logic [5:0]  bit_cnt_q;   // bits recebidos no frame
  logic [38:0] frame_q;     // ultimo frame completo, sem o RSV
  logic        frame_tgl_q;
  logic        miso_q;
  logic [31:0] rdata_q;     // dominio clk, lido aqui como quase-estatico

  // cs_n = 1 limpa a recepcao, todo frame comeca do zero
  always_ff @(posedge spi_sclk or posedge spi_cs_n) begin
    if (spi_cs_n) begin
      shift_q   <= '0;
      bit_cnt_q <= '0;
    end else if (bit_cnt_q < 6'd40) begin
      shift_q   <= {shift_q[37:0], spi_mosi};
      bit_cnt_q <= bit_cnt_q + 6'd1;
    end
  end

  // frame e toggle nao podem ser limpos pelo cs_n
  always_ff @(posedge spi_sclk or negedge rst_n) begin
    if (!rst_n) begin
      frame_q     <= '0;
      frame_tgl_q <= 1'b0;
    end else if (bit_cnt_q == 6'd39) begin   // so chega a 39 com cs_n = 0
      frame_q     <= {shift_q[38:32], shift_q[30:0], spi_mosi};
      frame_tgl_q <= ~frame_tgl_q;
    end
  end

  // MISO muda na descida. O bit 39 da resposta e sempre 0, entao o reset em 0 ja
  // deixa o 1o bit pronto antes da 1a subida.
  logic [39:0] tx_word;
  assign tx_word = {8'h00, rdata_q};

  always_ff @(negedge spi_sclk or posedge spi_cs_n) begin
    if (spi_cs_n)                miso_q <= 1'b0;
    else if (bit_cnt_q < 6'd40) miso_q <= tx_word[6'd39 - bit_cnt_q];
  end

  assign spi_miso = miso_q;

  // ---------------- dominio clk ----------------
  logic [2:0] tgl_sync_q;
  logic       frame_vld;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) tgl_sync_q <= '0;
    else        tgl_sync_q <= {tgl_sync_q[1:0], frame_tgl_q};
  end

  // [0] e [1] sao o sincronizador, [2] guarda o valor anterior
  assign frame_vld = tgl_sync_q[2] ^ tgl_sync_q[1];

  logic        rwb;
  logic [5:0]  addr;
  logic [31:0] wdata;
  assign {rwb, addr, wdata} = frame_q;

  logic [31:0] key_q [4];
  logic [31:0] iv_q [4];
  logic [31:0] cnt_hi_q, cnt_lo_q, num_blocks_q;
  logic [2:0]  mode_q;
  logic        decrypt_q, start_q;
  logic [3:0]  sys_ctrl_q;   // {PLL_DIV_SEL, PLL_ENABLE, MEM_SEL_AES}

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      key_q        <= '{default: '0};
      iv_q         <= '{default: '0};
      cnt_hi_q     <= '0;
      cnt_lo_q     <= '0;
      num_blocks_q <= '0;
      mode_q       <= '0;
      decrypt_q    <= 1'b0;
      start_q      <= 1'b0;
      sys_ctrl_q   <= '0;
    end else begin
      start_q <= 1'b0;
      // com o AES ocupado a configuracao (0x00-0x0B) fica travada: o AES captura no START
      // e esses registradores cruzam para o sys_clk sem sincronizador
      if (frame_vld && !rwb && !(aes_busy_i && addr <= AES_CONTROL)) begin
        case (addr)
          6'h00, 6'h01, 6'h02, 6'h03: key_q[addr[1:0]] <= wdata;
          6'h04, 6'h05, 6'h06, 6'h07: iv_q[addr[1:0]]  <= wdata;
          CNT_HI:      cnt_hi_q     <= wdata;
          CNT_LO:      cnt_lo_q     <= wdata;
          NUM_BLOCKS:  num_blocks_q <= wdata;
          AES_CONTROL: begin
            mode_q    <= wdata[4:2];
            decrypt_q <= wdata[1];
            start_q   <= wdata[0];
          end
          SYS_CONTROL: sys_ctrl_q   <= wdata[3:0];
          default: ;   // R, NOP e enderecos livres: escrita ignorada
        endcase
      end
    end
  end

  // leitura: o 1o frame de leitura carrega rdata_q, que sai no frame seguinte
  logic [31:0] rmux;
  always_comb begin
    rmux = '0;
    case (addr)
      6'h00, 6'h01, 6'h02, 6'h03: rmux = key_q[addr[1:0]];
      6'h04, 6'h05, 6'h06, 6'h07: rmux = iv_q[addr[1:0]];
      CNT_HI:      rmux = cnt_hi_q;
      CNT_LO:      rmux = cnt_lo_q;
      NUM_BLOCKS:  rmux = num_blocks_q;
      AES_CONTROL: rmux = {27'b0, mode_q, decrypt_q, 1'b0};  // START le 0
      AES_STATUS:  rmux = {20'b0, aes_blocks_done_i, aes_error_i, aes_done_i, aes_busy_i};
      VERSION_A:   rmux = VERSION;
      SYS_CONTROL: rmux = {28'b0, sys_ctrl_q};
      SYS_STATUS:  rmux = {31'b0, pll_locked_i};
      default:     rmux = '0;
    endcase
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)                              rdata_q <= '0;
    else if (frame_vld && rwb && addr != NOP) rdata_q <= rmux;
  end

  assign cfg_key_o        = {key_q[0], key_q[1], key_q[2], key_q[3]};
  assign cfg_iv_o         = {iv_q[0], iv_q[1], iv_q[2], iv_q[3]};
  assign cfg_counter_o    = {cnt_hi_q, cnt_lo_q};
  assign cfg_num_blocks_o = num_blocks_q;
  assign cfg_mode_o       = mode_q;
  assign cfg_decrypt_o    = decrypt_q;
  assign aes_start_o      = start_q;
  assign mem_sel_aes_o    = sys_ctrl_q[0];
  assign pll_enable_o     = sys_ctrl_q[1];
  assign pll_div_sel_o    = sys_ctrl_q[3:2];

endmodule
