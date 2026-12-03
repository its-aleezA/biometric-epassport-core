// =============================================================================
// sha256_initial_hash.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   Initial hash value (IV) H0..H7 defined by the SHA-256 standard:
//   first 32 bits of the fractional parts of the square roots of the
//   first 8 primes (2, 3, 5, 7, 11, 13, 17, 19).
//   Loaded into sha256_registers at the start of every new message.
//
// HARDWARE
//   Constant wires only (no logic, no clock).
//
// ORDER
//   iv = {H0, H1, H2, H3, H4, H5, H6, H7}   (H0 in [255:224])
// =============================================================================

module sha256_initial_hash (
    output wire [255:0] iv
);

    localparam [31:0] H0_INIT = 32'h6a09e667;
    localparam [31:0] H1_INIT = 32'hbb67ae85;
    localparam [31:0] H2_INIT = 32'h3c6ef372;
    localparam [31:0] H3_INIT = 32'ha54ff53a;
    localparam [31:0] H4_INIT = 32'h510e527f;
    localparam [31:0] H5_INIT = 32'h9b05688c;
    localparam [31:0] H6_INIT = 32'h1f83d9ab;
    localparam [31:0] H7_INIT = 32'h5be0cd19;

    assign iv = {H0_INIT, H1_INIT, H2_INIT, H3_INIT,
                 H4_INIT, H5_INIT, H6_INIT, H7_INIT};

endmodule
