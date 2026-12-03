`timescale 1ns/1ps
// Simple testbench for sha256_input_buffer
// Test 1: "abc"                  -> 1 beat  (3 bytes)
// Test 2: "abcdefghijklmnopqrst" -> 2 beats (16 + 4 bytes)
module sha256_input_buffer_tb;

    reg          clk = 0, rst = 1, clear = 0;
    reg  [127:0] data_in   = 0;
    reg  [15:0]  data_keep = 0;
    reg          data_valid = 0, data_last = 0;
    wire         data_ready;

    wire [511:0] block_out;
    wire [6:0]   block_bytes;
    wire         block_last, block_valid;
    wire [63:0]  msg_len_bits;
    reg          block_ready = 1;          // padding stage always ready
    wire         busy, protocol_error;

    sha256_input_buffer dut (
        .clk(clk), .rst(rst), .clear(clear),
        .data_in(data_in), .data_keep(data_keep),
        .data_valid(data_valid), .data_last(data_last), .data_ready(data_ready),
        .block_out(block_out), .block_bytes(block_bytes), .block_last(block_last),
        .msg_len_bits(msg_len_bits), .block_valid(block_valid), .block_ready(block_ready),
        .busy(busy), .protocol_error(protocol_error)
    );

    always #5 clk = ~clk;                  // 100 MHz clock

    // Send one 128-bit beat (waits until data_ready)
    task send_beat(input [127:0] d, input [15:0] k, input l);
        begin
            @(negedge clk);
            data_in = d; data_keep = k; data_valid = 1; data_last = l;
            @(posedge clk);
            while (!data_ready) @(posedge clk);
            @(negedge clk);
            data_valid = 0; data_last = 0;
        end
    endtask

    // Print every block the buffer outputs
    always @(posedge clk)
        if (block_valid && block_ready) begin
            $display("block_out    = %h", block_out);
            $display("block_bytes  = %0d", block_bytes);
            $display("block_last   = %0d", block_last);
            $display("msg_len_bits = %0d", msg_len_bits);
            $display("error        = %0d\n", protocol_error);
        end

    initial begin
        $dumpfile("sha256_input_buffer_tb.vcd");   // waveform file
        $dumpvars(0, sha256_input_buffer_tb);

        repeat (3) @(posedge clk);
        rst = 0;

        // ---------- Test 1: "abc" (3 bytes, one beat) ----------
        $display("=== Test 1: \"abc\" (expect 3 bytes, 24 bits) ===");
        send_beat({"abc", 104'h0}, 16'hE000, 1);        // keep = top 3 bytes
        repeat (5) @(posedge clk);

        // ---------- Test 2: 20 bytes (two beats) ----------
        $display("=== Test 2: \"abcdefghijklmnopqrst\" (expect 20 bytes, 160 bits) ===");
        send_beat("abcdefghijklmnop",       16'hFFFF, 0); // full beat
        send_beat({"qrst", 96'h0},          16'hF000, 1); // last beat, 4 bytes
        repeat (5) @(posedge clk);

        $finish;
    end

endmodule
