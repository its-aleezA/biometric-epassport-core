// Top level: AXI4-Lite regs + supervisory FSM + SHA-256 + AES-128.
// >>> SHA ports are from the real docs; AES key/plaintext/rst names are still ASSUMED. <<<
module crypto_top (
    input  wire        aclk, aresetn,
    input  wire [6:0]  s_axi_awaddr, input wire s_axi_awvalid, output wire s_axi_awready,
    input  wire [31:0] s_axi_wdata,  input wire [3:0] s_axi_wstrb, input wire s_axi_wvalid, output wire s_axi_wready,
    output wire [1:0]  s_axi_bresp,  output wire s_axi_bvalid, input wire s_axi_bready,
    input  wire [6:0]  s_axi_araddr, input wire s_axi_arvalid, output wire s_axi_arready,
    output wire [31:0] s_axi_rdata,  output wire [1:0] s_axi_rresp, output wire s_axi_rvalid, input wire s_axi_rready,
    output wire        irq
);
    wire cmd_start, cmd_push, cmd_last, cmd_key_load;
    wire [127:0] blk_data, key_in; wire [4:0] last_bytes;
    wire st_busy, st_done, st_error, st_need_block, st_key_ready; wire [255:0] result;
    assign irq = st_done | st_error;

    crypto_axil_regs u_regs (.aclk(aclk), .aresetn(aresetn),
        .s_axi_awaddr(s_axi_awaddr), .s_axi_awvalid(s_axi_awvalid), .s_axi_awready(s_axi_awready),
        .s_axi_wdata(s_axi_wdata), .s_axi_wstrb(s_axi_wstrb), .s_axi_wvalid(s_axi_wvalid), .s_axi_wready(s_axi_wready),
        .s_axi_bresp(s_axi_bresp), .s_axi_bvalid(s_axi_bvalid), .s_axi_bready(s_axi_bready),
        .s_axi_araddr(s_axi_araddr), .s_axi_arvalid(s_axi_arvalid), .s_axi_arready(s_axi_arready),
        .s_axi_rdata(s_axi_rdata), .s_axi_rresp(s_axi_rresp), .s_axi_rvalid(s_axi_rvalid), .s_axi_rready(s_axi_rready),
        .cmd_start(cmd_start), .cmd_push(cmd_push), .cmd_key_load(cmd_key_load), .cmd_last(cmd_last),
        .blk_data(blk_data), .key_out(key_in), .last_bytes(last_bytes),
        .st_busy(st_busy), .st_done(st_done), .st_error(st_error),
        .st_need_block(st_need_block), .st_key_ready(st_key_ready), .result(result));

    wire sha_clear, sha_data_valid, sha_data_ready, sha_last, sha_digest_valid, sha_digest_ready, sha_perr;
    wire [127:0] sha_data; wire [15:0] sha_keep; wire [255:0] sha_digest;
    wire aes_key_load, aes_key_ready, aes_start, aes_ready, aes_valid;
    wire [127:0] aes_key, aes_pt, aes_ct;

    crypto_controller u_ctrl (.clk(aclk), .rst_n(aresetn),
        .cmd_start(cmd_start), .cmd_push(cmd_push), .cmd_last(cmd_last), .cmd_key_load(cmd_key_load),
        .blk_data(blk_data), .last_bytes(last_bytes), .key_in(key_in),
        .st_busy(st_busy), .st_done(st_done), .st_error(st_error),
        .st_need_block(st_need_block), .st_key_ready(st_key_ready), .result(result),
        .sha_clear(sha_clear), .sha_data(sha_data), .sha_keep(sha_keep), .sha_data_valid(sha_data_valid),
        .sha_data_ready(sha_data_ready), .sha_last(sha_last),
        .sha_digest_valid(sha_digest_valid), .sha_digest_ready(sha_digest_ready),
        .sha_digest(sha_digest), .sha_perr(sha_perr),
        .aes_key_load(aes_key_load), .aes_key(aes_key), .aes_key_ready(aes_key_ready),
        .aes_start(aes_start), .aes_pt(aes_pt), .aes_ready(aes_ready),
        .aes_valid(aes_valid), .aes_ct(aes_ct));

    // Ports per SHA256 module_interfaces.md (DATA_WIDTH=128, big-endian input)
    sha256_top #(.DATA_WIDTH(128), .LITTLE_ENDIAN_IN(0)) u_sha (.clk(aclk), .rst(~aresetn), .clear(sha_clear),
        .data_in(sha_data), .data_keep(sha_keep), .data_valid(sha_data_valid), .data_last(sha_last),
        .data_ready(sha_data_ready), .digest_out(sha_digest), .digest_valid(sha_digest_valid),
        .digest_ready(sha_digest_ready), .busy(), .done(), .protocol_error(sha_perr));

    // aes128_top ports per README_adaptation.md; key/plaintext/rst names ASSUMED
    aes128_top u_aes (.clk(aclk), .reset(~aresetn),
        .key_load(aes_key_load), .key(aes_key), .key_ready(aes_key_ready),
        .start(aes_start), .plaintext(aes_pt), .ready(aes_ready), .busy(),
        .valid(aes_valid), .done(), .ciphertext(aes_ct));
endmodule
