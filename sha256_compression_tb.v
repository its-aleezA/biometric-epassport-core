`timescale 1ns/1ps
// =============================================================================
// sha256_compression_tb.v
// Unit test for sha256_compression (+ schedule, constants, round) together
// with sha256_hash_update.
//   Test 1: one block  ("abc")                  -> final digest
//   Test 2: two blocks (NIST 448-bit message)   -> chaining H between blocks
// Also reports the number of clock cycles per block.
// =============================================================================
module sha256_compression_tb;

    reg          clk = 0, rst = 1, clear = 0, start = 0;
    reg  [511:0] block;
    reg  [255:0] hash_in;
    wire         busy, done;
    wire [255:0] working, hash_new;

    sha256_compression dut (
        .clk(clk), .rst(rst), .clear(clear), .start(start),
        .block(block), .hash_in(hash_in),
        .busy(busy), .done(done), .working(working)
    );

    sha256_hash_update upd (.hash_old(hash_in), .working(working), .hash_new(hash_new));

    always #5 clk = ~clk;

    integer errors = 0, cycles;

    task compress(input [511:0] b, input [255:0] h);
        begin
            @(negedge clk);
            block = b; hash_in = h; start = 1;
            @(negedge clk);
            start = 0; cycles = 1;
            while (!done) begin @(negedge clk); cycles = cycles + 1; end
        end
    endtask

    task check(input [255:0] exp_work, input [255:0] exp_hash, input [8*24:1] name);
        begin
            $display("%0s  (%0d cycles)", name, cycles);
            $display("  A..H    = %h", working);
            $display("  H new   = %h", hash_new);
            if (working === exp_work && hash_new === exp_hash) $display("  OK");
            else begin $display("  FAIL, expected %h", exp_hash); errors = errors + 1; end
        end
    endtask

    initial begin
        $dumpfile("sha256_compression_tb.vcd");
        $dumpvars(0, sha256_compression_tb);
        repeat (2) @(posedge clk);
        rst = 0;

        // ---- Test 1: "abc" (1 block) ----
        compress(512'h61626380000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000018,
                 256'h6a09e667bb67ae853c6ef372a54ff53a510e527f9b05688c1f83d9ab5be0cd19);
        check(256'h506e3058d39a216504d24d6cb85e2ce95ef50f24fb121210948d25b6961f4894,
              256'hba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad, "Test 1: abc");

        // ---- Test 2: NIST 448-bit message (2 blocks) ----
        compress(512'h6162636462636465636465666465666765666768666768696768696a68696a6b696a6b6c6a6b6c6d6b6c6d6e6c6d6e6f6d6e6f706e6f70718000000000000000,
                 256'h6a09e667bb67ae853c6ef372a54ff53a510e527f9b05688c1f83d9ab5be0cd19);
        check(256'h1bdc6f6f86126910f6f443f8bcfce92225d2430a2fc08f85acc75916962d8621,
              256'h85e655d6417a17953363376a624cde5c76e09589cac5f811cc4b32c1f20e533a, "Test 2: block 1 of 2");
        compress(512'h000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001c0,
                 256'h85e655d6417a17953363376a624cde5c76e09589cac5f811cc4b32c1f20e533a);
        check(256'h9ea7148b908c2123b25cef29a9f181dd2c5c4ed09a3929562aa1bb1327ccb387,
              256'h248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1, "Test 2: block 2 of 2");

        if (errors == 0) $display("COMPRESSION TEST PASSED");
        else             $display("COMPRESSION TEST FAILED (%0d errors)", errors);
        $finish;
    end
endmodule
