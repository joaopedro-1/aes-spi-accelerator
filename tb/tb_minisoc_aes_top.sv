`timescale 1ns/1ps
// TB semana 6: minisoc_aes_top + minisoc_memory, um clock so.
// - memoria carregada pelo porto externo e lida por hierarquia
// - os 6 modos com os vetores do NIST SP 800-38A (F.1 a F.5, chave 2b7e1516...),
//   cifra e depois decifra in-place voltando ao texto claro. PCBC nao tem vetor
//   oficial: esperado gerado com a lib cryptography do Python (CBC com ch = p ^ c).
// - vetores do modelo de referencia (tb/ref/aes_ref.py -> tb/vectors/aes_top.hex):
//   1, 2 e 256 blocos em cada um dos 6 modos, cifra e decifra (36 casos)
// - 256 blocos aleatorios em ECB e CBC: cifra + decifra tem que voltar ao original
// - ERROR: NUM_BLOCKS = 0 e 257, MODE = 6 e 7
// - DONE sticky ate o proximo START, START com BUSY ignorado
module tb_minisoc_aes_top;

  logic clk = 0, rst_n = 0;
  always #0.25 clk = ~clk;   // 2 GHz

  logic         start = 0, decrypt = 0;
  logic [127:0] key, iv;
  logic [63:0]  counter;
  logic [31:0]  num_blocks;
  logic [2:0]   mode;
  logic         busy, done, err, we;
  logic [8:0]   blocks_done;
  logic [9:0]   addr;
  logic [31:0]  wdata, rdata, unused_o;
  logic         sel_aes = 1, ext_we = 0;   // memoria e carregada pelo porto externo
  logic [9:0]   ext_addr = '0;
  logic [31:0]  ext_data = '0;
  int errors = 0;

  minisoc_aes_top dut (
    .clk(clk), .rst_n(rst_n), .start_i(start), .key_i(key), .iv_i(iv), .counter_i(counter),
    .num_blocks_i(num_blocks), .mode_i(mode), .decrypt_i(decrypt),
    .busy_o(busy), .done_o(done), .error_o(err), .blocks_done_o(blocks_done),
    .mem_wr_en_o(we), .mem_addr_o(addr), .mem_data_o(wdata), .mem_data_i(rdata)
  );

  minisoc_memory u_mem (
    .sel_aes_i(sel_aes),
    .mem_clk(clk), .mem_wr_en_i(ext_we), .mem_addr_i(ext_addr), .mem_data_i(ext_data), .mem_data_o(unused_o),
    .aes_clk(clk), .aes_wr_en_i(we), .aes_addr_i(addr), .aes_data_i(wdata), .aes_data_o(rdata)
  );

  localparam logic [127:0] K   = 128'h2b7e151628aed2a6abf7158809cf4f3c;
  localparam logic [127:0] IV  = 128'h000102030405060708090a0b0c0d0e0f;
  localparam logic [127:0] PT [4] = '{128'h6bc1bee22e409f96e93d7e117393172a, 128'hae2d8a571e03ac9c9eb76fac45af8e51,
                                      128'h30c81c46a35ce411e5fbc1191a0a52ef, 128'hf69f2445df4f9b17ad2b417be66c3710};
  localparam logic [127:0] CT [6][4] = '{
    '{128'h3ad77bb40d7a3660a89ecaf32466ef97, 128'hf5d3d58503b9699de785895a96fdbaaf,   // ECB
      128'h43b1cd7f598ece23881b00e3ed030688, 128'h7b0c785e27e8ad3f8223207104725dd4},
    '{128'h7649abac8119b246cee98e9b12e9197d, 128'h5086cb9b507219ee95db113a917678b2,   // CBC
      128'h73bed6b8e3c1743b7116e69e22229516, 128'h3ff1caa1681fac09120eca307586e1a7},
    '{128'h7649abac8119b246cee98e9b12e9197d, 128'h9e8baff12ad5270a0d1eef93d7037994,   // PCBC
      128'h5700b39803779fa35a3c600a49a163c0, 128'h33ae199f27379f21be6dd57d295cc87d},
    '{128'h3b3fd92eb72dad20333449f8e83cfb4a, 128'hc8a64537a0b3a93fcde3cdad9f1ce58b,   // CFB128
      128'h26751f67a3cbb140b1808cf187a4f4df, 128'hc04b05357c5d1c0eeac4c66f9ff7f2e6},
    '{128'h3b3fd92eb72dad20333449f8e83cfb4a, 128'h7789508d16918f03f53c52dac54ed825,   // OFB
      128'h9740051e9c5fecf64344f7a82260edcc, 128'h304c6528f659c77866a510d9c1d6ae5e},
    '{128'h874d6191b620e3261bef6864990db6ce, 128'h9806f66b7970fdff8617187bb9fffdff,   // CTR
      128'h5ae4df3edbd5d35e5b4f09020db03eab, 128'h1e031dda2fbe03d1792170a0f3009cee}};
  string NAME [6] = '{"ECB", "CBC", "PCBC", "CFB", "OFB", "CTR"};

  // escreve pelo porto externo (o array so pode ser escrito pelo always_ff da memoria)
  task automatic put(int b, logic [127:0] v);
    @(negedge clk) sel_aes = 0;
    for (int w = 0; w < 4; w++) begin
      ext_we = 1; ext_addr = 10'(4*b + w); ext_data = v[127 - 32*w -: 32];
      @(negedge clk);
    end
    ext_we = 0; sel_aes = 1;
  endtask

  function automatic logic [127:0] get(int b);
    return {u_mem.mem_q[4*b], u_mem.mem_q[4*b+1], u_mem.mem_q[4*b+2], u_mem.mem_q[4*b+3]};
  endfunction

  task automatic check(string what, logic [127:0] got, logic [127:0] exp);
    if (got !== exp) begin
      $display("ERRO %s: %h (esperado %h)", what, got, exp);
      errors++;
    end
  endtask

  task automatic run(logic [2:0] m, logic dec, int n);
    mode = m; decrypt = dec; num_blocks = n;
    @(negedge clk) start = 1;
    @(negedge clk) start = 0;
    while (!done) @(negedge clk);
  endtask

  logic [127:0] vec [8192];

  initial begin
    logic [127:0] orig [256];
    int t0, cyc;
    string vfile;
    int p, ncase, n;

    key = K; iv = IV;
    counter = '0;
    repeat (3) @(negedge clk);
    rst_n = 1;

    // 6 modos, cifra e decifra
    for (int m = 0; m < 6; m++) begin
      if (m == 5) begin               // CTR: bloco = IV ^ {0, ctr} = f0f1...fdfeff
        iv = 128'hf0f1f2f3f4f5f6f7_0000000000000000;
        counter = 64'hf8f9fafbfcfdfeff;
      end
      for (int b = 0; b < 4; b++) put(b, PT[b]);
      t0 = int'($realtime * 2);
      run(m[2:0], 1'b0, 4);
      cyc = int'($realtime * 2) - t0;
      check({NAME[m], " BUSY/ERROR"}, {busy, err}, 0);
      check({NAME[m], " BLOCKS_DONE"}, blocks_done, 4);
      for (int b = 0; b < 4; b++) check($sformatf("%s cifra bloco %0d", NAME[m], b), get(b), CT[m][b]);
      run(m[2:0], 1'b1, 4);
      for (int b = 0; b < 4; b++) check($sformatf("%s decifra bloco %0d", NAME[m], b), get(b), PT[b]);
      $display("%-4s ok (4 blocos em %0d ciclos)", NAME[m], cyc);
    end

    // vetores do modelo de referencia em Python
    begin
      p = 0; ncase = 0;
      if (!$value$plusargs("VEC=%s", vfile)) vfile = "tb/vectors/aes_top.hex";
      $readmemh(vfile, vec);
      while (vec[p][111:96] != 0) begin
        mode       = vec[p][122:120];
        decrypt    = vec[p][112];
        n          = int'(vec[p][111:96]);
        key        = vec[p+1];
        iv         = vec[p+2];
        counter    = vec[p+3][63:0];
        for (int b = 0; b < n; b++) put(b, vec[p+4+b]);
        run(mode, decrypt, n);
        check($sformatf("ref %s dec=%0d n=%0d BLOCKS_DONE", NAME[mode], decrypt, n), blocks_done, n);
        for (int b = 0; b < n; b++)
          check($sformatf("ref %s dec=%0d n=%0d bloco %0d", NAME[mode], decrypt, n, b), get(b), vec[p+4+n+b]);
        p += 4 + 2*n;
        ncase++;
      end
      $display("modelo de referencia: %0d casos (1, 2 e 256 blocos x 6 modos x cifra/decifra)", ncase);
    end

    // 256 blocos aleatorios, cifra + decifra
    iv = {$urandom, $urandom, $urandom, $urandom};
    key = {$urandom, $urandom, $urandom, $urandom};
    for (int m = 0; m < 2; m++) begin
      for (int b = 0; b < 256; b++) begin
        orig[b] = {$urandom, $urandom, $urandom, $urandom};
        put(b, orig[b]);
      end
      run(m[2:0], 1'b0, 256);
      check("256 blocos BLOCKS_DONE", blocks_done, 256);
      if (get(0) == orig[0]) begin
        $display("ERRO %s 256: bloco 0 nao mudou", NAME[m]);
        errors++;
      end
      run(m[2:0], 1'b1, 256);
      for (int b = 0; b < 256; b++) check($sformatf("%s 256 bloco %0d", NAME[m], b), get(b), orig[b]);
      $display("%-4s 256 blocos ida e volta ok", NAME[m]);
    end

    // configuracoes invalidas: ERROR + DONE, memoria intacta
    put(0, PT[0]);
    run(3'd0, 1'b0, 0);   check("ERROR NUM_BLOCKS=0",   {err, busy, blocks_done}, {2'b10, 9'd0});
    run(3'd0, 1'b0, 257); check("ERROR NUM_BLOCKS=257", {err, busy}, 2'b10);
    run(3'd6, 1'b0, 1);   check("ERROR MODE=6",         {err, busy}, 2'b10);
    run(3'd7, 1'b0, 1);   check("ERROR MODE=7",         {err, busy}, 2'b10);
    check("memoria intacta depois de ERROR", get(0), PT[0]);

    // DONE sticky, limpo no START aceito; START com BUSY ignorado
    key = K;
    run(3'd0, 1'b0, 1);
    check("ERROR limpo no START valido", err, 0);
    repeat (10) @(negedge clk);
    check("DONE sticky", done, 1);
    mode = 0; decrypt = 1; num_blocks = 1;
    @(negedge clk) start = 1;
    @(negedge clk) start = 0;
    check("DONE limpo no START", {done, busy}, 2'b01);
    repeat (5) @(negedge clk) start = 1;   // ignorado
    @(negedge clk) start = 0;
    while (!done) @(negedge clk);
    repeat (40) @(negedge clk);
    check("START com BUSY ignorado", get(0), PT[0]);

    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED: %0d erros", errors);
    $finish;
  end

  initial begin
    #2ms;
    $display("TEST FAILED: timeout");
    $finish;
  end

endmodule
