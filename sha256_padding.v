// =============================================================================
// sha256_padding.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   Receives 512-bit blocks from sha256_input_buffer and applies standard
//   SHA-256 padding to the END of the message:
//     message | 0x80 | 0x00 ... 0x00 | 64-bit message length (bits)
//
//   - Blocks that are not the last block pass straight through, unchanged.
//   - On the last block (in_last = 1), with n = in_bytes real bytes:
//       n = 0..55  : write 0x80 at byte n, length in bytes 56..63 -> 1 block
//       n = 56..63 : write 0x80 at byte n, send block,
//                    then one EXTRA block = zeros + length         -> 2 blocks
//       n = 64     : send block unchanged,
//                    then one EXTRA block = 0x80 + zeros + length  -> 2 blocks
//
//   Bytes after the message are already 0 (guaranteed by the input buffer),
//   so padding only needs to insert one 0x80 byte and the length field.
//
// POSITION
//   sha256_input_buffer --> [ sha256_padding ] --> controller / compression
//
// HANDSHAKE
//   Input  : in_valid / in_ready     (block taken when both high)
//   Output : out_valid / out_ready   (block taken when both high)
//   out_last = 1 marks the final padded block of the message.
//   While the extra block is being sent, in_ready = 0.
//
// BYTE ORDER
//   Byte 0 of the block = block[511:504] (SHA-256 big-endian).
//
// RESET
//   rst / clear : synchronous, active-high.
// =============================================================================

module sha256_padding (
    input  wire         clk,
    input  wire         rst,
    input  wire         clear,

    // ---------------- from sha256_input_buffer -----------------------------
    input  wire [511:0] in_block,
    input  wire [6:0]   in_bytes,      // real bytes in this block (0..64)
    input  wire         in_last,       // block contains end of message
    input  wire [63:0]  in_len_bits,   // total message length (valid with in_last)
    input  wire         in_valid,
    output wire         in_ready,

    // ---------------- to controller / compression --------------------------
    output wire [511:0] out_block,     // padded 512-bit block
    output wire         out_last,      // final block of the message
    output wire         out_valid,
    input  wire         out_ready
);

    // -------------------------------------------------------------------------
    // State for the optional extra block
    // -------------------------------------------------------------------------
    reg         extra_pending;   // an extra length-only block must be sent
    reg         extra_has_80;    // extra block starts with 0x80 (case n = 64)
    reg [63:0]  extra_len;       // message length saved for the extra block

    // -------------------------------------------------------------------------
    // Pad the current input block (combinational)
    // -------------------------------------------------------------------------
    wire fits_length = (in_bytes <= 7'd55);   // room for the 64-bit length
    wire need_extra  = in_last && !fits_length;

    reg [511:0] padded;
    integer i;

    always @(*) begin
        padded = in_block;

        // Insert 0x80 right after the last message byte (only if n < 64)
        if (in_last && in_bytes < 7'd64) begin
            for (i = 0; i < 64; i = i + 1)
                if (in_bytes == i)
                    padded[511 - 8*i -: 8] = 8'h80;
        end

        // Insert the 64-bit length into bytes 56..63 if it fits
        if (in_last && fits_length)
            padded[63:0] = in_len_bits;
    end

    // Extra block: [0x80 or 0x00][55 zero bytes][64-bit length]
    wire [511:0] extra_block = { (extra_has_80 ? 8'h80 : 8'h00), 440'b0, extra_len };

    // -------------------------------------------------------------------------
    // Output selection and handshake
    // -------------------------------------------------------------------------
    assign out_block = extra_pending ? extra_block : padded;
    assign out_valid = extra_pending ? 1'b1        : in_valid;
    assign out_last  = extra_pending ? 1'b1        : (in_last && !need_extra);
    assign in_ready  = !extra_pending && out_ready;

    always @(posedge clk) begin
        if (rst || clear) begin
            extra_pending <= 1'b0;
            extra_has_80  <= 1'b0;
            extra_len     <= 64'd0;
        end else if (extra_pending) begin
            if (out_ready)                       // extra block taken
                extra_pending <= 1'b0;
        end else if (in_valid && in_ready && need_extra) begin
            extra_pending <= 1'b1;               // schedule the extra block
            extra_has_80  <= (in_bytes == 7'd64);
            extra_len     <= in_len_bits;
        end
    end

endmodule
