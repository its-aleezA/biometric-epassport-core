`timescale 1ns/1ps
// =============================================================================
// sha256_top_tb.v
// System-level test for the complete SHA-256 core (sha256_top).
//
// The testbench plays the role of the DMA: it streams each message in
// 128-bit beats (valid / last / keep) with random idle gaps, and accepts the
// digest with random delays on digest_ready. Every digest is compared with
// the reference value from Simulation/test_vectors.txt (Python hashlib).
//
// Messages: empty, "abc", "hello", padding-boundary sizes (55/56/63/64/65,
// 119/120 bytes), NIST 448-bit message, and up to 1000 bytes (16 blocks).
// Results are also written to sha256_top_results.txt.
// =============================================================================
module sha256_top_tb;

    parameter LITTLE_ENDIAN_IN = 0;        // 1 = drive the bus like AXI DMA
    localparam MAXB = 1000;              // longest test message (bytes)

    reg          clk = 0, rst = 1, clear = 0;
    reg  [127:0] data_in   = 0;
    reg  [15:0]  data_keep = 0;
    reg          data_valid = 0, data_last = 0;
    wire         data_ready;
    wire [255:0] digest_out;
    wire         digest_valid, busy, done, protocol_error;
    reg          digest_ready = 0;

    sha256_top #(
        .DATA_WIDTH(128),
        .LITTLE_ENDIAN_IN(LITTLE_ENDIAN_IN)
    ) dut (
        .clk(clk), .rst(rst), .clear(clear),
        .data_in(data_in), .data_keep(data_keep),
        .data_valid(data_valid), .data_last(data_last), .data_ready(data_ready),
        .digest_out(digest_out), .digest_valid(digest_valid), .digest_ready(digest_ready),
        .busy(busy), .done(done), .protocol_error(protocol_error)
    );

    always #5 clk = ~clk;                  // 100 MHz

    integer passed = 0, failed = 0, fd;
    integer cycle = 0;
    always @(posedge clk) cycle = cycle + 1;

    // ---------------------------------------------------------------------
    // Stream one message and check its digest.
    // msg is right-aligned: byte i of the message = msg[8*(len-1-i) +: 8]
    // ---------------------------------------------------------------------
    task run_test(input [8*40:1] name, input integer len,
                  input [8*MAXB-1:0] msg, input [255:0] expected);
        integer pos, j, nb, t0;
        reg [7:0] byte_v;
        begin
            t0  = cycle;
            pos = 0;
            // ---- send beats (at least one beat, even for an empty message)
            while (pos < len || (len == 0 && pos == 0)) begin
                @(negedge clk);
                while ($random & 1) @(negedge clk);          // random idle gap
                nb = (len - pos > 16) ? 16 : (len - pos);
                data_in = 0; data_keep = 0;
                for (j = 0; j < nb; j = j + 1) begin
                    byte_v = msg[8*(len-1-(pos+j)) +: 8];
                    if (LITTLE_ENDIAN_IN) begin
                        data_in[8*j +: 8]       = byte_v;  data_keep[j]    = 1'b1;
                    end else begin
                        data_in[127-8*j -: 8]   = byte_v;  data_keep[15-j] = 1'b1;
                    end
                end
                data_valid = 1;
                data_last  = (pos + nb >= len);
                @(posedge clk);
                while (!data_ready) @(posedge clk);
                pos = pos + ((nb == 0) ? 1 : nb);
                @(negedge clk);
                data_valid = 0; data_last = 0;
            end

            // ---- wait for the digest, accept it after a random delay
            while (!digest_valid) @(negedge clk);
            repeat ($random & 3) @(negedge clk);
            digest_ready = 1;
            if (digest_out === expected && !protocol_error) begin
                passed = passed + 1;
                $display("PASS  %-28s %5d bytes  %5d cycles  %h", name, len, cycle - t0, digest_out);
                $fdisplay(fd, "PASS  %-28s %5d bytes  %5d cycles  %h", name, len, cycle - t0, digest_out);
            end else begin
                failed = failed + 1;
                $display("FAIL  %-28s got %h expected %h", name, digest_out, expected);
                $fdisplay(fd, "FAIL  %-28s got %h expected %h", name, digest_out, expected);
            end
            @(negedge clk);
            digest_ready = 0;
        end
    endtask

    initial begin
        $dumpfile("sha256_top_tb.vcd");
        $dumpvars(0, sha256_top_tb);
        fd = $fopen("sha256_top_results.txt", "w");

        repeat (3) @(posedge clk);
        rst = 0;

        run_test("empty", 0,
                 8000'h0,
                 256'he3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855);
        run_test("abc", 3,
                 8000'h616263,
                 256'hba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad);
        run_test("hello", 5,
                 8000'h68656c6c6f,
                 256'h2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824);
        run_test("1 byte", 1,
                 8000'h61,
                 256'hca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb);
        run_test("NIST 448-bit", 56,
                 8000'h6162636462636465636465666465666765666768666768696768696a68696a6b696a6b6c6a6b6c6d6b6c6d6e6c6d6e6f6d6e6f706e6f7071,
                 256'h248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1);
        run_test("55 bytes (max 1 block)", 55,
                 8000'h61616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161,
                 256'h9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318);
        run_test("56 bytes (2 blocks)", 56,
                 8000'h6161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161,
                 256'hb35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a);
        run_test("63 bytes", 63,
                 8000'h616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161,
                 256'h7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34);
        run_test("64 bytes (exact block)", 64,
                 8000'h61616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161,
                 256'hffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb);
        run_test("65 bytes", 65,
                 8000'h6161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161616161,
                 256'h635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0);
        run_test("119 bytes", 119,
                 8000'h000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f606162636465666768696a6b6c6d6e6f70717273747576,
                 256'hda18797ed7c3a777f0847f429724a2d8cd5138e6ed2895c3fa1a6d39d18f7ec6);
        run_test("120 bytes", 120,
                 8000'h000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f606162636465666768696a6b6c6d6e6f7071727374757677,
                 256'hf52b23db1fbb6ded89ef42a23ce0c8922c45f25c50b568a93bf1c075420bbb7c);
        run_test("quick brown fox", 43,
                 8000'h54686520717569636b2062726f776e20666f78206a756d7073206f76657220746865206c617a7920646f67,
                 256'hd7a8fbb307d7809469ca9abcb0082e4f8d5651e46d3cdb762d02d0bf37c9e592);
        run_test("200 bytes pattern", 200,
                 8000'h030a11181f262d343b424950575e656c737a81888f969da4abb2b9c0c7ced5dce3eaf1f8ff060d141b222930373e454c535a61686f767d848b9299a0a7aeb5bcc3cad1d8dfe6edf4fb020910171e252c333a41484f565d646b727980878e959ca3aab1b8bfc6cdd4dbe2e9f0f7fe050c131a21282f363d444b525960676e757c838a91989fa6adb4bbc2c9d0d7dee5ecf3fa01080f161d242b323940474e555c636a71787f868d949ba2a9b0b7bec5ccd3dae1e8eff6fd040b121920272e353c434a51585f666d74,
                 256'h2c7e18c942ef065b526a2d4e5546283749cd3ddfb51d8fc71f42717363685f46);
        run_test("1000 bytes biometric-like", 1000,
                 8000'h05172b4159738fadcdef1339618bb7e515477bb1e9235f9ddd1f63a9f13b87d52577cb2179d32f8ded4fb31981eb57c535a71b910983ff7dfd7f0389119b27b545d76b019933cf6d0daf53f9a14bf7a55507bb7129e39f5d1ddfa36931fbc79565370be1b9936f4d2d0ff3d9c1ab978575675b5149433f3d3d3f4349515b67758597abc1d9f30f2d4d6f93b9e10b376595c7fb3169a3df1d5d9fe32971bb0755a5f74ba1f953af0d6dcf3399016bd745b5279b1189037ffd7dff8309911ba735c557eb8119b34fed8d2fd37921cb7725d5873bf1a9631fdd9d5f23e9b17b4715e5b78b613913efcdad8f7359412b1705f5e7dbd1c9c3bfbdbdbfc3c9d1dbe7f505172b4159738fadcdef1339618bb7e515477bb1e9235f9ddd1f63a9f13b87d52577cb2179d32f8ded4fb31981eb57c535a71b910983ff7dfd7f0389119b27b545d76b019933cf6d0daf53f9a14bf7a55507bb7129e39f5d1ddfa36931fbc79565370be1b9936f4d2d0ff3d9c1ab978575675b5149433f3d3d3f4349515b67758597abc1d9f30f2d4d6f93b9e10b376595c7fb3169a3df1d5d9fe32971bb0755a5f74ba1f953af0d6dcf3399016bd745b5279b1189037ffd7dff8309911ba735c557eb8119b34fed8d2fd37921cb7725d5873bf1a9631fdd9d5f23e9b17b4715e5b78b613913efcdad8f7359412b1705f5e7dbd1c9c3bfbdbdbfc3c9d1dbe7f505172b4159738fadcdef1339618bb7e515477bb1e9235f9ddd1f63a9f13b87d52577cb2179d32f8ded4fb31981eb57c535a71b910983ff7dfd7f0389119b27b545d76b019933cf6d0daf53f9a14bf7a55507bb7129e39f5d1ddfa36931fbc79565370be1b9936f4d2d0ff3d9c1ab978575675b5149433f3d3d3f4349515b67758597abc1d9f30f2d4d6f93b9e10b376595c7fb3169a3df1d5d9fe32971bb0755a5f74ba1f953af0d6dcf3399016bd745b5279b1189037ffd7dff8309911ba735c557eb8119b34fed8d2fd37921cb7725d5873bf1a9631fdd9d5f23e9b17b4715e5b78b613913efcdad8f7359412b1705f5e7dbd1c9c3bfbdbdbfc3c9d1dbe7f505172b4159738fadcdef1339618bb7e515477bb1e9235f9ddd1f63a9f13b87d52577cb2179d32f8ded4fb31981eb57c535a71b910983ff7dfd7f0389119b27b545d76b019933cf6d0daf53f9a14bf7a55507bb7129e39f5d1ddfa36931fbc79565370be1b9936f4d2d0ff3d9c1ab978575675b5149433f3d3d3f4349515b67758597abc1d9f30f2d4d6f93b9e10b376595c7fb3169a3df1d5d9fe32971bb0755a5f74ba1f953af0d6dcf3399016bd745b5279b1189037ffd7dff8309911ba735c557eb8119b34fed8d2fd37921cb7725d5873bf1a9631fdd9d5f23e9b17b4715e5b78b613913efcd,
                 256'h2067ac3b7d6635c892d1f9f53ea333b656d90f311850f620c6105e6534725b33);

        $display("----------------------------------------------");
        $display("SHA-256 TOP: %0d passed, %0d failed", passed, failed);
        $fdisplay(fd, "SHA-256 TOP: %0d passed, %0d failed", passed, failed);
        $fclose(fd);
        $finish;
    end
endmodule
