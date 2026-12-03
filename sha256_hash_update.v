// =============================================================================
// sha256_hash_update.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   After the 64 rounds of one block, add the working registers A..H to the
//   previous hash state H0..H7 (each addition modulo 2^32):
//     H0_new = H0 + A,  H1_new = H1 + B, ...,  H7_new = H7 + H
//   The result is stored by sha256_registers (load = 1).
//
// HARDWARE
//   Eight 32-bit adders, combinational (carry chains in the FPGA).
//
// ORDER
//   all buses = {word0, word1, ..., word7}, word0 in [255:224]
// =============================================================================

module sha256_hash_update (
    input  wire [255:0] hash_old,    // {H0..H7} from sha256_registers
    input  wire [255:0] working,     // {A..H}   from sha256_compression
    output wire [255:0] hash_new     // {H0..H7} new
);

    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_add
            assign hash_new[255 - 32*i -: 32] =
                   hash_old[255 - 32*i -: 32] + working[255 - 32*i -: 32];
        end
    endgenerate

endmodule
