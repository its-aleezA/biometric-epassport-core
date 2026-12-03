// AXI4-Lite slave register file (32-bit). Multi-word fields are MSB-word-first:
// word0 holds the most significant 32 bits, so writing/reading words 0..N-1 in order
// matches the hex string (e.g. key 000102..0f -> word0=0x00010203).
// 0x00 CTRL   [0] start(W1P) [1] push(W1P) [2] last(R/W) [3] key_load(W1P)
// 0x04 STATUS [0] busy [1] done [2] error [3] need_block [4] key_ready  (RO)
// 0x08 LAST_BYTES [4:0] = valid bytes (0..16) in the final block (0 = empty message)
// 0x10..0x1C KEY[0..3]            0x20..0x2C BLOCK[0..3]
// 0x30..0x4C RESULT[0..7] (RO)
module crypto_axil_regs (
    input  wire        aclk, aresetn,
    input  wire [6:0]  s_axi_awaddr, input wire s_axi_awvalid, output reg s_axi_awready,
    input  wire [31:0] s_axi_wdata, input wire [3:0] s_axi_wstrb, input wire s_axi_wvalid, output reg s_axi_wready,
    output reg  [1:0]  s_axi_bresp, output reg s_axi_bvalid, input wire s_axi_bready,
    input  wire [6:0]  s_axi_araddr, input wire s_axi_arvalid, output reg s_axi_arready,
    output reg  [31:0] s_axi_rdata, output reg [1:0] s_axi_rresp, output reg s_axi_rvalid, input wire s_axi_rready,
    // to controller
    output reg         cmd_start, cmd_push, cmd_key_load,
    output wire        cmd_last,
    output wire [127:0] blk_data, key_out,
    output wire [4:0]   last_bytes,
    input  wire        st_busy, st_done, st_error, st_need_block, st_key_ready,
    input  wire [255:0] result
);
    reg        last_q;
    reg [31:0] blk [0:3];
    reg [31:0] key [0:3];
    reg [4:0]  lastb;
    assign cmd_last     = last_q;
    assign blk_data     = {blk[0], blk[1], blk[2], blk[3]};
    assign key_out      = {key[0], key[1], key[2], key[3]};
    assign last_bytes   = lastb;

    wire wr_fire = s_axi_awvalid && s_axi_wvalid && !s_axi_bvalid && !s_axi_awready;
    wire [6:0] wa = s_axi_awaddr;
    integer i;
    always @(posedge aclk) begin
        if (!aresetn) begin
            s_axi_awready <= 0; s_axi_wready <= 0; s_axi_bvalid <= 0; s_axi_bresp <= 0;
            cmd_start <= 0; cmd_push <= 0; cmd_key_load <= 0; last_q <= 0;
            lastb <= 0;
            for (i=0;i<4;i=i+1) begin blk[i] <= 0; key[i] <= 0; end
        end else begin
            cmd_start <= 0; cmd_push <= 0; cmd_key_load <= 0;
            s_axi_awready <= wr_fire; s_axi_wready <= wr_fire;
            if (wr_fire) begin
                case (wa[6:2])
                  5'h00: begin
                      cmd_start    <= s_axi_wdata[0];
                      cmd_push     <= s_axi_wdata[1];
                      last_q       <= s_axi_wdata[2];
                      cmd_key_load <= s_axi_wdata[3];
                  end
                  5'h02: lastb <= s_axi_wdata[4:0];
                  5'h04,5'h05,5'h06,5'h07: key[wa[3:2]] <= s_axi_wdata;
                  5'h08,5'h09,5'h0A,5'h0B: blk[wa[3:2]] <= s_axi_wdata;
                  default: ;
                endcase
                s_axi_bvalid <= 1; s_axi_bresp <= 0;
            end else if (s_axi_bvalid && s_axi_bready) s_axi_bvalid <= 0;
        end
    end

    wire [6:0] ra = s_axi_araddr;
    reg [31:0] rd;
    always @* begin
        rd = 32'd0;
        case (ra[6:2])
          5'h00: rd = {29'd0, last_q, 2'b00};
          5'h01: rd = {27'd0, st_key_ready, st_need_block, st_error, st_done, st_busy};
          5'h02: rd = {27'd0, lastb};
          5'h04,5'h05,5'h06,5'h07: rd = key[ra[3:2]];
          5'h08,5'h09,5'h0A,5'h0B: rd = blk[ra[3:2]];
          5'h0C: rd = result[255:224]; 5'h0D: rd = result[223:192];
          5'h0E: rd = result[191:160]; 5'h0F: rd = result[159:128];
          5'h10: rd = result[127:96];  5'h11: rd = result[95:64];
          5'h12: rd = result[63:32];   5'h13: rd = result[31:0];
          default: rd = 32'd0;
        endcase
    end
    always @(posedge aclk) begin
        if (!aresetn) begin s_axi_arready <= 0; s_axi_rvalid <= 0; s_axi_rresp <= 0; s_axi_rdata <= 0; end
        else begin
            s_axi_arready <= s_axi_arvalid && !s_axi_rvalid && !s_axi_arready;
            if (s_axi_arvalid && s_axi_arready) begin s_axi_rdata <= rd; s_axi_rvalid <= 1; end
            else if (s_axi_rvalid && s_axi_rready) s_axi_rvalid <= 0;
        end
    end
endmodule
