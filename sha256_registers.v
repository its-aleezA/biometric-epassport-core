// =============================================================================
// sha256_registers.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   Stores the 256-bit hash state H0..H7 between message blocks.
//
//   - init : load the standard initial values (IV) -> start of a new message
//   - load : store the new hash state after a block has been compressed
//            (hash_in = old H + working registers A..H, computed in
//             sha256_hash_update.v)
//   After the last block, hash_out IS the final SHA-256 digest.
//
// HARDWARE
//   8 x 32-bit registers = 256 flip-flops.
//
// TIMING
//   Both init and load take effect on the rising clock edge.
//   If both are high in the same cycle, init wins.
//
// RESET
//   rst : synchronous, active-high. Registers are loaded with the IV.
//
// ORDER
//   hash_out = {H0, H1, H2, H3, H4, H5, H6, H7}  (H0 in [255:224])
//   This is also the standard digest byte order (big-endian).
// =============================================================================

module sha256_registers (
    input  wire         clk,
    input  wire         rst,

    input  wire         init,       // load initial values (new message)
    input  wire         load,       // store updated hash state (block done)
    input  wire [255:0] iv,         // from sha256_initial_hash
    input  wire [255:0] hash_in,    // from sha256_hash_update

    output wire [255:0] hash_out,   // current state / final digest
    output wire [31:0]  h0, h1, h2, h3, h4, h5, h6, h7   // individual words
);

    reg [31:0] H [0:7];
    integer i;

    always @(posedge clk) begin
        if (rst || init) begin
            for (i = 0; i < 8; i = i + 1)
                H[i] <= iv[255 - 32*i -: 32];
        end else if (load) begin
            for (i = 0; i < 8; i = i + 1)
                H[i] <= hash_in[255 - 32*i -: 32];
        end
    end

    assign h0 = H[0];  assign h1 = H[1];  assign h2 = H[2];  assign h3 = H[3];
    assign h4 = H[4];  assign h5 = H[5];  assign h6 = H[6];  assign h7 = H[7];

    assign hash_out = {H[0], H[1], H[2], H[3], H[4], H[5], H[6], H[7]};

endmodule
