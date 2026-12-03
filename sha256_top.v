// =============================================================================
// sha256_top.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem (Member 1)
//
// PURPOSE
//   Complete SHA-256 core. Takes the message as a 128-bit stream and returns
//   the standard 256-bit SHA-256 digest.
//
// DATAPATH
//   data stream
//     -> sha256_input_buffer   (beats -> 512-bit blocks, length counter)
//     -> sha256_padding        (0x80 + zeros + 64-bit length, extra block)
//     -> sha256_compression    (64 iterative rounds: schedule, K, round)
//     -> sha256_hash_update    (H + A..H)
//     -> sha256_registers      (H0..H7, IV from sha256_initial_hash)
//     -> digest_out
//   sha256_controller sequences the blocks.
//
// INPUT STREAM (AXI4-Stream style)
//   A beat is taken when data_valid && data_ready.
//   data_last marks the final beat; data_keep marks its valid bytes
//   (one bit per byte, contiguous from the first byte).
//   Empty message: one beat with data_last = 1 and data_keep = 0.
//   Byte order: see LITTLE_ENDIAN_IN (0 = first byte in data_in[127:120]).
//
// OUTPUT
//   digest_out = {H0..H7}, standard order (e.g. "abc" -> ba7816bf...15ad)
//   digest_valid stays high until digest_ready = 1.
//   For AES: block 1 = digest_out[255:128], block 2 = digest_out[127:0].
//
// LATENCY (per 512-bit block)  ~ 68 clock cycles
//   (+1 for IV load on the first block of each message)
//
// RESET
//   rst   : synchronous, active-high
//   clear : synchronous, active-high soft reset (abort current message)
// =============================================================================

module sha256_top #(
    parameter DATA_WIDTH       = 128,   // input beat width (32/64/128/256/512)
    parameter LITTLE_ENDIAN_IN = 0      // 1 = byte 0 in data_in[7:0] (AXI DMA)
)(
    input  wire                    clk,
    input  wire                    rst,
    input  wire                    clear,

    // ---------------- message input stream ----------------------------------
    input  wire [DATA_WIDTH-1:0]   data_in,
    input  wire [DATA_WIDTH/8-1:0] data_keep,
    input  wire                    data_valid,
    input  wire                    data_last,
    output wire                    data_ready,

    // ---------------- digest output -----------------------------------------
    output wire [255:0]            digest_out,
    output wire                    digest_valid,
    input  wire                    digest_ready,

    // ---------------- status ------------------------------------------------
    output wire                    busy,
    output wire                    done,            // 1-cycle: digest accepted
    output wire                    protocol_error
);

    // ---------------- input buffer -> padding -------------------------------
    wire [511:0] buf_block;
    wire [6:0]   buf_bytes;
    wire         buf_last, buf_valid, buf_ready, buf_busy;
    wire [63:0]  buf_len_bits;

    sha256_input_buffer #(
        .DATA_WIDTH      (DATA_WIDTH),
        .LITTLE_ENDIAN_IN(LITTLE_ENDIAN_IN)
    ) u_buffer (
        .clk           (clk),
        .rst           (rst),
        .clear         (clear),
        .data_in       (data_in),
        .data_keep     (data_keep),
        .data_valid    (data_valid),
        .data_last     (data_last),
        .data_ready    (data_ready),
        .block_out     (buf_block),
        .block_bytes   (buf_bytes),
        .block_last    (buf_last),
        .msg_len_bits  (buf_len_bits),
        .block_valid   (buf_valid),
        .block_ready   (buf_ready),
        .busy          (buf_busy),
        .protocol_error(protocol_error)
    );

    // ---------------- padding -> controller / compression -------------------
    wire [511:0] pad_block;
    wire         pad_last, pad_valid, pad_ready;

    sha256_padding u_padding (
        .clk        (clk),
        .rst        (rst),
        .clear      (clear),
        .in_block   (buf_block),
        .in_bytes   (buf_bytes),
        .in_last    (buf_last),
        .in_len_bits(buf_len_bits),
        .in_valid   (buf_valid),
        .in_ready   (buf_ready),
        .out_block  (pad_block),
        .out_last   (pad_last),
        .out_valid  (pad_valid),
        .out_ready  (pad_ready)
    );

    // ---------------- controller --------------------------------------------
    wire comp_start, comp_done, comp_busy;
    wire hash_init, hash_load, ctrl_busy;

    sha256_controller u_ctrl (
        .clk         (clk),
        .rst         (rst),
        .clear       (clear),
        .blk_valid   (pad_valid),
        .blk_last    (pad_last),
        .blk_ready   (pad_ready),
        .comp_start  (comp_start),
        .comp_done   (comp_done),
        .hash_init   (hash_init),
        .hash_load   (hash_load),
        .digest_valid(digest_valid),
        .digest_ready(digest_ready),
        .busy        (ctrl_busy)
    );

    // ---------------- hash state --------------------------------------------
    wire [255:0] iv, hash_cur, hash_new, working;
    wire [31:0]  h0, h1, h2, h3, h4, h5, h6, h7;   // for waveform viewing

    sha256_initial_hash u_iv (.iv(iv));

    sha256_registers u_regs (
        .clk     (clk),
        .rst     (rst),
        .init    (hash_init),
        .load    (hash_load),
        .iv      (iv),
        .hash_in (hash_new),
        .hash_out(hash_cur),
        .h0(h0), .h1(h1), .h2(h2), .h3(h3),
        .h4(h4), .h5(h5), .h6(h6), .h7(h7)
    );

    // ---------------- compression -------------------------------------------
    sha256_compression u_comp (
        .clk    (clk),
        .rst    (rst),
        .clear  (clear),
        .start  (comp_start),
        .block  (pad_block),
        .hash_in(hash_cur),
        .busy   (comp_busy),
        .done   (comp_done),
        .working(working)
    );

    sha256_hash_update u_update (
        .hash_old(hash_cur),
        .working (working),
        .hash_new(hash_new)
    );

    // ---------------- outputs -----------------------------------------------
    assign digest_out = hash_cur;
    assign done       = digest_valid && digest_ready;
    assign busy       = buf_busy | ctrl_busy | pad_valid;

endmodule
