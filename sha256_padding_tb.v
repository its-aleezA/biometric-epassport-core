`timescale 1ns/1ps
// =============================================================================
// sha256_padding_tb.v
// Unit test for sha256_padding. Drives blocks directly (as the input buffer
// would) and checks every padded output block against the reference model.
// Cases: pass-through, "abc", empty message, 56 bytes (extra block),
//        64 bytes (extra block starting with 0x80).
// =============================================================================
module sha256_padding_tb;

    reg          clk = 0, rst = 1, clear = 0;
    reg  [511:0] in_block    = 0;
    reg  [6:0]   in_bytes    = 0;
    reg          in_last     = 0;
    reg  [63:0]  in_len_bits = 0;
    reg          in_valid    = 0;
    wire         in_ready;
    wire [511:0] out_block;
    wire         out_last, out_valid;
    reg          out_ready   = 1;

    sha256_padding dut (
        .clk(clk), .rst(rst), .clear(clear),
        .in_block(in_block), .in_bytes(in_bytes), .in_last(in_last),
        .in_len_bits(in_len_bits), .in_valid(in_valid), .in_ready(in_ready),
        .out_block(out_block), .out_last(out_last),
        .out_valid(out_valid), .out_ready(out_ready)
    );

    always #5 clk = ~clk;

    localparam N_EXP = 7;
    reg [511:0] expected [0:N_EXP-1];
    integer     n_out = 0, errors = 0;

    // Check every block that leaves the padding stage
    always @(posedge clk)
        if (out_valid && out_ready) begin
            if (n_out < N_EXP && out_block === expected[n_out])
                $display("  block %0d OK   last=%0d  %h", n_out, out_last, out_block);
            else begin
                $display("  block %0d FAIL last=%0d  %h", n_out, out_last, out_block);
                errors = errors + 1;
            end
            n_out = n_out + 1;
        end

    task send_block(input [511:0] b, input [6:0] n, input l, input [63:0] len);
        begin
            @(negedge clk);
            in_block = b; in_bytes = n; in_last = l; in_len_bits = len; in_valid = 1;
            @(posedge clk);
            while (!in_ready) @(posedge clk);
            @(negedge clk);
            in_valid = 0;
            repeat (3) @(posedge clk);      // let any extra block come out
        end
    endtask

    initial begin
        $dumpfile("sha256_padding_tb.vcd");
        $dumpvars(0, sha256_padding_tb);
        expected[0] = 512'h61616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161;
        expected[1] = 512'h61626380000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000018;
        expected[2] = 512'h80000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000;
        expected[3] = 512'h61616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161618000000000000000;
        expected[4] = 512'h000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001c0;
        expected[5] = 512'h61616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161;
        expected[6] = 512'h80000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000200;
        repeat (2) @(posedge clk);
        rst = 0;

        $display("--- 64 bytes, not last (pass-through) (expect 1 block(s))");
        send_block(512'h61616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161, 7'd64, 1'b0, 64'd0);
        $display("--- \"abc\" last, 3 bytes (expect 1 block(s))");
        send_block(512'h61626300000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000, 7'd3, 1'b1, 64'd24);
        $display("--- empty message (expect 1 block(s))");
        send_block(512'h00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000, 7'd0, 1'b1, 64'd0);
        $display("--- 56 bytes last -> extra block (expect 2 block(s))");
        send_block(512'h61616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161610000000000000000, 7'd56, 1'b1, 64'd448);
        $display("--- 64 bytes last -> extra block (expect 2 block(s))");
        send_block(512'h61616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161, 7'd64, 1'b1, 64'd512);

        repeat (3) @(posedge clk);
        if (errors == 0 && n_out == N_EXP) $display("PADDING TEST PASSED (%0d blocks)", n_out);
        else $display("PADDING TEST FAILED (%0d errors, %0d/%0d blocks)", errors, n_out, N_EXP);
        $finish;
    end
endmodule
