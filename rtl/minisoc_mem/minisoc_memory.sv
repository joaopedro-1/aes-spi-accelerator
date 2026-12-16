`timescale 1ns/1ps
// Memoria compartilhada (Block Guide secao 7): 1024 x 32, single-port, leitura sincrona.
// MEM_SEL_AES escolhe o dono do porto, inclusive o clock (mem_clk ou sys_clk).
// A troca so pode acontecer com os dois lados parados (secao 7.2), por isso o mux de
// clock simples. Sem reset: o conteudo inicial e indefinido (secao 7.3).
module minisoc_memory (
  input  logic        sel_aes_i,
  // interface externa MEMORY DATA
  input  logic        mem_clk,
  input  logic        mem_wr_en_i,
  input  logic [9:0]  mem_addr_i,
  input  logic [31:0] mem_data_i,
  output logic [31:0] mem_data_o,
  // AES
  input  logic        aes_clk,
  input  logic        aes_wr_en_i,
  input  logic [9:0]  aes_addr_i,
  input  logic [31:0] aes_data_i,
  output logic [31:0] aes_data_o
);

  logic [31:0] mem_q [1024];
  logic [31:0] rdata_q;
  logic        clk, wr_en;
  logic [9:0]  addr;
  logic [31:0] wdata;

  assign clk   = sel_aes_i ? aes_clk     : mem_clk;
  assign wr_en = sel_aes_i ? aes_wr_en_i : mem_wr_en_i;
  assign addr  = sel_aes_i ? aes_addr_i  : mem_addr_i;
  assign wdata = sel_aes_i ? aes_data_i  : mem_data_i;

  always_ff @(posedge clk) begin
    if (wr_en) mem_q[addr] <= wdata;
    else       rdata_q     <= mem_q[addr];
  end

  assign mem_data_o = rdata_q;
  assign aes_data_o = rdata_q;

endmodule
