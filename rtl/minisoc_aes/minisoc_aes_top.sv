`timescale 1ns/1ps
// AES engine (Block Guide secao 8): key_exp + dp + FSM multi-bloco + modos.
// Roda no sys_clk. No START captura a configuracao, expande a chave e, para cada bloco,
// le 4 palavras, processa e escreve as 4 de volta no mesmo lugar (in-place).
//
// Modos (blk = bloco lido, ch = registrador de chaining, comeca no IV):
//   ECB  out = AES(blk)
//   CBC  enc: out = E(blk ^ ch), ch = out       dec: out = D(blk) ^ ch, ch = blk
//   PCBC enc: out = E(blk ^ ch), ch = blk ^ out dec: out = D(blk) ^ ch, ch = blk ^ out
//   CFB  out = blk ^ E(ch), ch = (dec ? blk : out)
//   OFB  out = blk ^ E(ch), ch = E(ch)
//   CTR  out = blk ^ E(IV ^ {64'b0, ctr}), ctr++
// So ECB/CBC/PCBC usam a decifra do AES, os outros sempre cifram.
module minisoc_aes_top (
  input  logic         clk,
  input  logic         rst_n,
  // configuracao (estavel durante a operacao) e comando
  input  logic         start_i,
  input  logic [127:0] key_i,
  input  logic [127:0] iv_i,
  input  logic [63:0]  counter_i,
  input  logic [31:0]  num_blocks_i,
  input  logic [2:0]   mode_i,
  input  logic         decrypt_i,
  // status
  output logic         busy_o,
  output logic         done_o,
  output logic         error_o,
  output logic [8:0]   blocks_done_o,
  // porto da memoria (leitura com 1 ciclo de latencia)
  output logic         mem_wr_en_o,
  output logic [9:0]   mem_addr_o,
  output logic [31:0]  mem_data_o,
  input  logic [31:0]  mem_data_i
);

  localparam logic [2:0] ECB = 3'd0, CBC = 3'd1, PCBC = 3'd2, CFB = 3'd3, OFB = 3'd4, CTR = 3'd5;

  typedef enum logic [2:0] {IDLE, KEY, READ, CRYPT, WRITE} state_t;
  state_t state_q;

  logic [2:0]   mode_q;
  logic         dec_q;
  logic [8:0]   nblk_q, idx_q;    // blocos pedidos (1..256) e bloco atual
  logic [2:0]   cnt_q;            // palavra dentro do bloco
  logic [127:0] blk_q, out_q, ch_q, iv_q;
  logic [63:0]  ctr_q;
  logic         busy_q, done_q, err_q, dp_start;

  // ---------------- AES-128 ----------------
  logic         ke_start, ke_ready, dp_dec, dp_done;
  logic [3:0]   rnd;
  logic [127:0] rk, dp_in, dp_out;

  minisoc_aes_key_exp u_key_exp (
    .clk(clk), .rst_n(rst_n), .start_i(ke_start), .key_i(key_i),
    .rnd_i(rnd), .rk_o(rk), .ready_o(ke_ready)
  );

  /* verilator lint_off PINCONNECTEMPTY */
  minisoc_aes_dp u_dp (
    .clk(clk), .rst_n(rst_n), .start_i(dp_start), .decrypt_i(dp_dec),
    .block_i(dp_in), .rk_i(rk), .rnd_o(rnd), .block_o(dp_out),
    .busy_o(), .done_o(dp_done)
  );
  /* verilator lint_on PINCONNECTEMPTY */

  // ---------------- modos ----------------
  logic         inv;   // usa a decifra do AES
  logic [127:0] res, ch_next;

  assign inv    = dec_q && (mode_q == ECB || mode_q == CBC || mode_q == PCBC);
  assign dp_dec = inv;

  always_comb begin
    case (mode_q)
      CBC, PCBC: dp_in = inv ? blk_q : blk_q ^ ch_q;
      CFB, OFB:  dp_in = ch_q;
      CTR:       dp_in = iv_q ^ {64'b0, ctr_q};
      default:   dp_in = blk_q;
    endcase
  end

  always_comb begin
    case (mode_q)
      CBC, PCBC: res = inv ? dp_out ^ ch_q : dp_out;
      ECB:       res = dp_out;
      default:   res = dp_out ^ blk_q;
    endcase
  end

  always_comb begin
    case (mode_q)
      CBC:     ch_next = dec_q ? blk_q : res;
      PCBC:    ch_next = blk_q ^ res;
      CFB:     ch_next = dec_q ? blk_q : res;
      OFB:     ch_next = dp_out;
      default: ch_next = ch_q;
    endcase
  end

  // ---------------- controle ----------------
  logic cfg_ok;
  assign cfg_ok = num_blocks_i != 32'd0 && num_blocks_i <= 32'd256 && mode_i <= CTR;

  assign ke_start = start_i && !busy_q && cfg_ok;
  assign dp_start = (state_q == CRYPT) && (cnt_q == 3'd0);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q <= IDLE;
      busy_q  <= 1'b0;
      done_q  <= 1'b0;
      err_q   <= 1'b0;
      idx_q   <= '0;
      cnt_q   <= '0;
    end else begin
      case (state_q)
        IDLE: if (start_i) begin
          done_q <= !cfg_ok;          // config invalida termina na hora, com ERROR
          err_q  <= !cfg_ok;
          busy_q <= cfg_ok;
          idx_q  <= '0;
          cnt_q  <= '0;
          if (cfg_ok) state_q <= KEY;
        end
        KEY: if (ke_ready) state_q <= READ;
        READ: begin                   // endereco em cnt 0..3, dado chega em 1..4
          cnt_q <= cnt_q + 3'd1;
          if (cnt_q == 3'd4) begin
            cnt_q   <= '0;
            state_q <= CRYPT;
          end
        end
        CRYPT: begin
          cnt_q <= 3'd1;
          if (dp_done) begin
            cnt_q   <= '0;
            state_q <= WRITE;
          end
        end
        WRITE: begin
          cnt_q <= cnt_q + 3'd1;
          if (cnt_q == 3'd3) begin
            cnt_q <= '0;
            idx_q <= idx_q + 9'd1;
            if (idx_q + 9'd1 == nblk_q) begin
              busy_q  <= 1'b0;
              done_q  <= 1'b1;
              state_q <= IDLE;
            end else begin
              state_q <= READ;
            end
          end
        end
        default: state_q <= IDLE;
      endcase
    end
  end

  // dados: sem reset, so valem durante a operacao
  always_ff @(posedge clk) begin
    if (state_q == IDLE && start_i) begin
      mode_q <= mode_i;
      dec_q  <= decrypt_i;
      nblk_q <= num_blocks_i[8:0];
      ch_q   <= iv_i;
      iv_q   <= iv_i;
      ctr_q  <= counter_i;
    end
    if (state_q == READ && cnt_q != 3'd0) blk_q <= {blk_q[95:0], mem_data_i};
    if (state_q == CRYPT && dp_done) begin
      out_q <= res;
      ch_q  <= ch_next;
      ctr_q <= ctr_q + 64'd1;
    end
  end

  assign mem_wr_en_o   = (state_q == WRITE);
  assign mem_addr_o    = {idx_q[7:0], cnt_q[1:0]};
  assign mem_data_o    = out_q[127 - 32*cnt_q[1:0] -: 32];
  assign busy_o        = busy_q;
  assign done_o        = done_q;
  assign error_o       = err_q;
  assign blocks_done_o = idx_q;

endmodule
