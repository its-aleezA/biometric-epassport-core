// =============================================================================
// sha256_message_schedule.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   Produces the message schedule word W_t for round t = 0..63.
//     t = 0..15  : W_t = word t of the padded block
//     t = 16..63 : W_t = sigma1(W[t-2]) + W[t-7] + sigma0(W[t-15]) + W[t-16]
//
// ARCHITECTURE: rolling 16-word window (resource-efficient)
//   Only 16 words are stored, not 64 (512 flip-flops instead of 2048).
//   The window always holds W_t .. W_t+15:
//       win[0] = W_t   (output for the current round)
//       win[15]= W_t+15
//   Each `advance`, the window shifts by one and the newest word is computed:
//       W_t+16 = sigma1(win[14]) + win[9] + sigma0(win[1]) + win[0]
//
// USAGE (driven by sha256_compression)
//   load    = 1 : copy the 16 words of `block` into the window (round 0 ready)
//   advance = 1 : move to the next round (once per round)
//   wt          : W for the current round
// =============================================================================

module sha256_message_schedule (
    input  wire         clk,
    input  wire         load,
    input  wire         advance,
    input  wire [511:0] block,
    output wire [31:0]  wt
);

    reg [31:0] win [0:15];

    // ---------------- split block into W0..W15 ------------------------------
    wire [31:0] bw [0:15];
    sha256_block_parser u_parser (
        .block(block),
        .w0 (bw[0]),  .w1 (bw[1]),  .w2 (bw[2]),  .w3 (bw[3]),
        .w4 (bw[4]),  .w5 (bw[5]),  .w6 (bw[6]),  .w7 (bw[7]),
        .w8 (bw[8]),  .w9 (bw[9]),  .w10(bw[10]), .w11(bw[11]),
        .w12(bw[12]), .w13(bw[13]), .w14(bw[14]), .w15(bw[15])
    );

    // ---------------- next word ---------------------------------------------
    wire [31:0] s0, s1;
    sha256_small_sigma0 u_s0 (.x(win[1]),  .y(s0));
    sha256_small_sigma1 u_s1 (.x(win[14]), .y(s1));

    wire [31:0] w_next = s1 + win[9] + s0 + win[0];

    // ---------------- window register ---------------------------------------
    integer i;
    always @(posedge clk) begin
        if (load) begin
            for (i = 0; i < 16; i = i + 1)
                win[i] <= bw[i];
        end else if (advance) begin
            for (i = 0; i < 15; i = i + 1)
                win[i] <= win[i+1];
            win[15] <= w_next;
        end
    end

    assign wt = win[0];

endmodule
