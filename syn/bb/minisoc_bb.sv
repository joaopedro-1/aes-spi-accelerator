// Caixas-pretas para a sintese e o Formality (so as portas).
// minisoc_pll_mock: modelo de integracao (LIM-PLL-01), no chip seria uma macro analogica.
// minisoc_memory:   1024 x 32 seria uma macro SRAM. Em flip-flops vira ~33 mil FFs e
//                   domina area, potencia e tempo de compilacao.
module minisoc_pll_mock (
  input  logic       clk,
  input  logic       rst_n,
  input  logic       enable_i,
  input  logic [1:0] div_sel_i,
  output logic       sys_clk_o,
  output logic       locked_o
);
endmodule

module minisoc_memory (
  input  logic        sel_aes_i,
  input  logic        mem_clk,
  input  logic        mem_wr_en_i,
  input  logic [9:0]  mem_addr_i,
  input  logic [31:0] mem_data_i,
  output logic [31:0] mem_data_o,
  input  logic        aes_clk,
  input  logic        aes_wr_en_i,
  input  logic [9:0]  aes_addr_i,
  input  logic [31:0] aes_data_i,
  output logic [31:0] aes_data_o
);
endmodule
