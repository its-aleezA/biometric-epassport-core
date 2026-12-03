`timescale 1ns/1ps
// =============================================================================
// sha256_round_tb.v
// Unit test for sha256_round (+ Ch, Maj, Sigma0, Sigma1).
// Applies rounds 0 and 1 of the "abc" message starting from the IV and
// checks A..H against the reference model. Purely combinational test.
// =============================================================================
module sha256_round_tb;

    reg  [255:0] state_in;
    reg  [31:0]  k, w;
    wire [255:0] state_out;

    sha256_round dut (.state_in(state_in), .k(k), .w(w), .state_out(state_out));

    integer errors = 0;

    task check(input [255:0] got, input [255:0] exp, input integer r);
        begin
            $display("Round %0d", r);
            $display("  A=%h B=%h C=%h D=%h", got[255:224], got[223:192], got[191:160], got[159:128]);
            $display("  E=%h F=%h G=%h H=%h", got[127:96],  got[95:64],   got[63:32],   got[31:0]);
            if (got === exp) $display("  OK");
            else begin $display("  FAIL, expected %h", exp); errors = errors + 1; end
        end
    endtask

    initial begin
        // Round 0: state = IV, K0, W0 ("abc")
        state_in = 256'h6a09e667bb67ae853c6ef372a54ff53a510e527f9b05688c1f83d9ab5be0cd19;
        k = 32'h428a2f98;  w = 32'h61626380;
        #1 check(state_out, 256'h5d6aebcd6a09e667bb67ae853c6ef372fa2a4622510e527f9b05688c1f83d9ab, 0);

        // Round 1: feed result back, K1, W1
        state_in = state_out;
        k = 32'h71374491;  w = 32'h00000000;
        #1 check(state_out, 256'h5a6ad9ad5d6aebcd6a09e667bb67ae8578ce7989fa2a4622510e527f9b05688c, 1);

        if (errors == 0) $display("ROUND TEST PASSED");
        else             $display("ROUND TEST FAILED (%0d errors)", errors);
        $finish;
    end
endmodule
