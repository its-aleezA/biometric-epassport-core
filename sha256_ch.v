// =============================================================================
// sha256_ch.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// Choose function:  Ch(x, y, z) = (x AND y) XOR (NOT x AND z)
//   For every bit: if x = 1 take the bit of y, if x = 0 take the bit of z.
//   (a 32-bit wide bitwise 2:1 multiplexer)
//
// Used in each round as Ch(E, F, G).  Combinational, 32 LUTs approx.
// =============================================================================

module sha256_ch (
    input  wire [31:0] x,
    input  wire [31:0] y,
    input  wire [31:0] z,
    output wire [31:0] ch
);

    assign ch = (x & y) ^ (~x & z);

endmodule
