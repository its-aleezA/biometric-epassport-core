// =============================================================================
// sha256_sigma_functions.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// "Small" sigma functions, used in the MESSAGE SCHEDULE:
//   sigma0(x) = ROTR7(x)  XOR ROTR18(x) XOR SHR3(x)
//   sigma1(x) = ROTR17(x) XOR ROTR19(x) XOR SHR10(x)
//
// ROTRn(x) = rotate right  = {x[n-1:0], x[31:n]}
// SHRn(x)  = shift right   = {n'b0,     x[31:n]}   (zeros enter from the left)
// Combinational.
// =============================================================================

module sha256_small_sigma0 (
    input  wire [31:0] x,
    output wire [31:0] y
);
    assign y = {x[6:0],  x[31:7]}  ^     // ROTR 7
               {x[17:0], x[31:18]} ^     // ROTR 18
               {3'b000,  x[31:3]};       // SHR  3
endmodule


module sha256_small_sigma1 (
    input  wire [31:0] x,
    output wire [31:0] y
);
    assign y = {x[16:0], x[31:17]} ^     // ROTR 17
               {x[18:0], x[31:19]} ^     // ROTR 19
               {10'b0,   x[31:10]};      // SHR  10
endmodule
