// =============================================================================
// sha256_big_sigma.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// "Big" Sigma functions, used in the COMPRESSION ROUNDS:
//   Sigma0(x) = ROTR2(x)  XOR ROTR13(x) XOR ROTR22(x)    -> applied to A
//   Sigma1(x) = ROTR6(x)  XOR ROTR11(x) XOR ROTR25(x)    -> applied to E
//
// ROTRn(x) = rotate right by n = {x[n-1:0], x[31:n]}
// Rotations are just re-wiring in hardware (zero logic); only the XORs cost LUTs.
// Combinational.
// =============================================================================

module sha256_big_sigma0 (
    input  wire [31:0] x,
    output wire [31:0] y
);
    assign y = {x[1:0],  x[31:2]}  ^     // ROTR 2
               {x[12:0], x[31:13]} ^     // ROTR 13
               {x[21:0], x[31:22]};      // ROTR 22
endmodule


module sha256_big_sigma1 (
    input  wire [31:0] x,
    output wire [31:0] y
);
    assign y = {x[5:0],  x[31:6]}  ^     // ROTR 6
               {x[10:0], x[31:11]} ^     // ROTR 11
               {x[24:0], x[31:25]};      // ROTR 25
endmodule
