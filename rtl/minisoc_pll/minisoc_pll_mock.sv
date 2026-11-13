`timescale 1ns/1ps
// PLL mock (Block Guide secao 4.1). Modelo de integracao, nao e um PLL de verdade.
// Referencia clk de 2 GHz, divisor /1 /2 /4 /8. Depois do enable espera um numero
// pseudoaleatorio de ciclos de clk (LFSR) e entao sobe locked_o e libera sys_clk_o.
// Desabilitado: locked_o = 0 e sys_clk_o parado em 0.
module minisoc_pll_mock #(
  parameter int unsigned    LOCK_MIN = 4096,    // ciclos minimos ate o lock (~2 us)
  parameter logic [7:0]     SEED     = 8'hA5
) (
  input  logic       clk,
  input  logic       rst_n,
  input  logic       enable_i,
  input  logic [1:0] div_sel_i,
  output logic       sys_clk_o,
  output logic       locked_o
);

  logic [7:0]  lfsr_q;
  logic [13:0] lock_cnt_q;
  logic        en_q, locked_q;
  logic [1:0]  div_q;
  logic [2:0]  div_cnt_q;

  // LFSR de 8 bits livre (x^8 + x^6 + x^5 + x^4 + 1)
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) lfsr_q <= SEED;
    else        lfsr_q <= {lfsr_q[6:0], lfsr_q[7] ^ lfsr_q[5] ^ lfsr_q[4] ^ lfsr_q[3]};
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      en_q       <= 1'b0;
      locked_q   <= 1'b0;
      lock_cnt_q <= '0;
      div_q      <= '0;
    end else begin
      en_q <= enable_i;
      if (!enable_i) begin
        locked_q <= 1'b0;
      end else if (!en_q) begin
        // subida do enable: sorteia LOCK_MIN + 0..8160 ciclos (2 a 6 us em 2 GHz)
        lock_cnt_q <= 14'(LOCK_MIN) + {1'b0, lfsr_q, 5'b0};
      end else if (!locked_q) begin
        if (lock_cnt_q == 14'd1) locked_q <= 1'b1;
        lock_cnt_q <= lock_cnt_q - 14'd1;
      end
      // o divisor so muda com o PLL fora do lock, entao nao tem troca no meio do clock
      if (!locked_q) div_q <= div_sel_i;
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)        div_cnt_q <= '0;
    else if (!locked_q) div_cnt_q <= '0;
    else               div_cnt_q <= div_cnt_q + 3'd1;
  end

  // gate atualizado na descida (clk em 0), assim o /1 nao tem pulso cortado
  logic gate_q;
  always_ff @(negedge clk or negedge rst_n) begin
    if (!rst_n) gate_q <= 1'b0;
    else        gate_q <= locked_q;
  end

  logic clk_div;
  always_comb begin
    case (div_q)
      2'd0:    clk_div = clk;
      2'd1:    clk_div = div_cnt_q[0];
      2'd2:    clk_div = div_cnt_q[1];
      default: clk_div = div_cnt_q[2];
    endcase
  end

  assign sys_clk_o = gate_q & clk_div;
  assign locked_o  = locked_q;

endmodule
