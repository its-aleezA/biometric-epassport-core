// =============================================================================
// sha256_round.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   ONE SHA-256 compression round (combinational):
//     T1 = H + Sigma1(E) + Ch(E,F,G) + K_t + W_t
//     T2 = Sigma0(A) + Maj(A,B,C)
//     A' = T1 + T2     B' = A    C' = B    D' = C
//     E' = D + T1      F' = E    G' = F    H' = G
//   All additions modulo 2^32.
//
//   This block is reused 64 times by sha256_compression (iterative / folded
//   architecture -> small area, 1 round per clock).
//
// ORDER
//   state = {A, B, C, D, E, F, G, H}   (A in [255:224])
// =============================================================================

module sha256_round (
    input  wire [255:0] state_in,   // {A..H} before the round
    input  wire [31:0]  k,          // K_t
    input  wire [31:0]  w,          // W_t
    output wire [255:0] state_out   // {A..H} after the round
);

    // ---------------- unpack ------------------------------------------------
    wire [31:0] a = state_in[255:224];
    wire [31:0] b = state_in[223:192];
    wire [31:0] c = state_in[191:160];
    wire [31:0] d = state_in[159:128];
    wire [31:0] e = state_in[127:96];
    wire [31:0] f = state_in[95:64];
    wire [31:0] g = state_in[63:32];
    wire [31:0] h = state_in[31:0];

    // ---------------- functions ---------------------------------------------
    wire [31:0] big_s0, big_s1, ch, maj;

    sha256_big_sigma0 u_bs0 (.x(a), .y(big_s0));
    sha256_big_sigma1 u_bs1 (.x(e), .y(big_s1));
    sha256_ch         u_ch  (.x(e), .y(f), .z(g), .ch(ch));
    sha256_maj        u_maj (.x(a), .y(b), .z(c), .maj(maj));

    // ---------------- temporaries -------------------------------------------
    wire [31:0] t1 = h + big_s1 + ch + k + w;
    wire [31:0] t2 = big_s0 + maj;

    // ---------------- new state ---------------------------------------------
    assign state_out = { t1 + t2,    // A
                         a,          // B
                         b,          // C
                         c,          // D
                         d + t1,     // E
                         e,          // F
                         f,          // G
                         g };        // H

endmodule
