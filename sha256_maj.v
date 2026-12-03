// =============================================================================
// sha256_maj.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// Majority function:  Maj(x, y, z) = (x AND y) XOR (x AND z) XOR (y AND z)
//   For every bit: output is 1 if at least two of x, y, z are 1.
//
// Used in each round as Maj(A, B, C).  Combinational.
// =============================================================================

module sha256_maj (
    input  wire [31:0] x,
    input  wire [31:0] y,
    input  wire [31:0] z,
    output wire [31:0] maj
);

    assign maj = (x & y) ^ (x & z) ^ (y & z);

endmodule
