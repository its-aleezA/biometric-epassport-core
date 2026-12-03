// =============================================================================
// sha256_block_parser.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   Splits one 512-bit padded block into the 16 message words W0..W15
//   (32 bits each), using SHA-256 big-endian order:
//     W0  = block[511:480]   (first 4 message bytes)
//     W1  = block[479:448]
//     ...
//     W15 = block[31:0]      (last 4 bytes = low half of the length field)
//
// HARDWARE
//   Pure wiring (no logic). Exists to make the word mapping explicit and
//   to keep it in one place for the schedule and the testbenches.
// =============================================================================

module sha256_block_parser (
    input  wire [511:0] block,
    output wire [31:0]  w0,  w1,  w2,  w3,
    output wire [31:0]  w4,  w5,  w6,  w7,
    output wire [31:0]  w8,  w9,  w10, w11,
    output wire [31:0]  w12, w13, w14, w15
);

    assign w0  = block[511:480];
    assign w1  = block[479:448];
    assign w2  = block[447:416];
    assign w3  = block[415:384];
    assign w4  = block[383:352];
    assign w5  = block[351:320];
    assign w6  = block[319:288];
    assign w7  = block[287:256];
    assign w8  = block[255:224];
    assign w9  = block[223:192];
    assign w10 = block[191:160];
    assign w11 = block[159:128];
    assign w12 = block[127:96];
    assign w13 = block[95:64];
    assign w14 = block[63:32];
    assign w15 = block[31:0];

endmodule
