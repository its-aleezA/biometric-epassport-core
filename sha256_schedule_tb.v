`timescale 1ns/1ps
// =============================================================================
// sha256_schedule_tb.v
// Unit test for sha256_message_schedule (+ block_parser, small sigmas).
// Loads the padded "abc" block and checks W0..W63 against the reference model.
// =============================================================================
module sha256_schedule_tb;

    reg          clk = 0, load = 0, advance = 0;
    reg  [511:0] block;
    wire [31:0]  wt;

    sha256_message_schedule dut (
        .clk(clk), .load(load), .advance(advance), .block(block), .wt(wt)
    );

    always #5 clk = ~clk;

    reg [31:0] expected [0:63];
    integer t, errors = 0;

    initial begin
        $dumpfile("sha256_schedule_tb.vcd");
        $dumpvars(0, sha256_schedule_tb);
        expected[0] = 32'h61626380;
        expected[1] = 32'h00000000;
        expected[2] = 32'h00000000;
        expected[3] = 32'h00000000;
        expected[4] = 32'h00000000;
        expected[5] = 32'h00000000;
        expected[6] = 32'h00000000;
        expected[7] = 32'h00000000;
        expected[8] = 32'h00000000;
        expected[9] = 32'h00000000;
        expected[10] = 32'h00000000;
        expected[11] = 32'h00000000;
        expected[12] = 32'h00000000;
        expected[13] = 32'h00000000;
        expected[14] = 32'h00000000;
        expected[15] = 32'h00000018;
        expected[16] = 32'h61626380;
        expected[17] = 32'h000f0000;
        expected[18] = 32'h7da86405;
        expected[19] = 32'h600003c6;
        expected[20] = 32'h3e9d7b78;
        expected[21] = 32'h0183fc00;
        expected[22] = 32'h12dcbfdb;
        expected[23] = 32'he2e2c38e;
        expected[24] = 32'hc8215c1a;
        expected[25] = 32'hb73679a2;
        expected[26] = 32'he5bc3909;
        expected[27] = 32'h32663c5b;
        expected[28] = 32'h9d209d67;
        expected[29] = 32'hec8726cb;
        expected[30] = 32'h702138a4;
        expected[31] = 32'hd3b7973b;
        expected[32] = 32'h93f5997f;
        expected[33] = 32'h3b68ba73;
        expected[34] = 32'haff4ffc1;
        expected[35] = 32'hf10a5c62;
        expected[36] = 32'h0a8b3996;
        expected[37] = 32'h72af830a;
        expected[38] = 32'h9409e33e;
        expected[39] = 32'h24641522;
        expected[40] = 32'h9f47bf94;
        expected[41] = 32'hf0a64f5a;
        expected[42] = 32'h3e246a79;
        expected[43] = 32'h27333ba3;
        expected[44] = 32'h0c4763f2;
        expected[45] = 32'h840abf27;
        expected[46] = 32'h7a290d5d;
        expected[47] = 32'h065c43da;
        expected[48] = 32'hfb3e89cb;
        expected[49] = 32'hcc7617db;
        expected[50] = 32'hb9e66c34;
        expected[51] = 32'ha9993667;
        expected[52] = 32'h84badedd;
        expected[53] = 32'hc21462bc;
        expected[54] = 32'h1487472c;
        expected[55] = 32'hb20f7a99;
        expected[56] = 32'hef57b9cd;
        expected[57] = 32'hebe6b238;
        expected[58] = 32'h9fe3095e;
        expected[59] = 32'h78bc8d4b;
        expected[60] = 32'ha43fcf15;
        expected[61] = 32'h668b2ff8;
        expected[62] = 32'heeaba2cc;
        expected[63] = 32'h12b1edeb;
        // padded block for "abc"
        block = 512'h61626380000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000018;

        @(negedge clk); load = 1;
        @(negedge clk); load = 0;

        for (t = 0; t < 64; t = t + 1) begin
            if (wt !== expected[t]) begin
                $display("  W%0d = %h  FAIL (expected %h)", t, wt, expected[t]);
                errors = errors + 1;
            end else
                $display("  W%0d = %h  OK", t, wt);
            advance = 1;
            @(negedge clk);
        end
        advance = 0;

        if (errors == 0) $display("SCHEDULE TEST PASSED (64 words)");
        else             $display("SCHEDULE TEST FAILED (%0d errors)", errors);
        $finish;
    end
endmodule
