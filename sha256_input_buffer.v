// =============================================================================
// sha256_input_buffer.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   Receives the message as a stream of DATA_WIDTH-bit beats (AXI4-Stream
//   style: valid / ready / last / keep), packs the beats into 512-bit blocks,
//   and hands each block to the next stage (padding) with a valid/ready
//   handshake. It also counts the message length in hardware.
//
//   This module does NOT pad. It only delivers:
//     - block_out      : 512-bit block, message bytes MSB-first, unused bytes = 0
//     - block_bytes    : number of real message bytes in this block (0..64)
//     - block_last     : this block contains the end of the message
//     - msg_len_bits   : total message length in bits (valid with block_last)
//   The padding stage uses these to add 0x80, zeros and the 64-bit length.
//
// POSITION IN THE SYSTEM
//   Testbench / AXI DMA (MM2S) --stream--> [ input_buffer ] --block--> padding
//                                                                  --> compression
//
// BYTE ORDER
//   SHA-256 is big-endian: the first message byte must end up in block_out[511:504].
//   - LITTLE_ENDIAN_IN = 0 : first byte of each beat is in data_in[DW-1 -: 8]
//                            (convenient for testbenches)
//   - LITTLE_ENDIAN_IN = 1 : first byte of each beat is in data_in[7:0]
//                            (this is how the Xilinx AXI DMA delivers DDR bytes)
//   data_keep follows the same convention as data_in (keep[i] <-> byte i of the
//   bus as wired), exactly like AXI4-Stream TKEEP.
//
// PROTOCOL RULES (checked; violation sets protocol_error)
//   - Every beat except the last must be full (all keep bits = 1).
//   - The last beat's valid bytes must be contiguous, starting at the first byte.
//   - An empty message is a single beat with data_last = 1 and data_keep = 0.
//
// HANDSHAKE
//   A beat is accepted when data_valid && data_ready on the rising clock edge.
//   A block is consumed when block_valid && block_ready on the rising clock edge.
//   While a block is waiting to be consumed, data_ready = 0 (back-pressure).
//
// RESET
//   rst   : synchronous, active-high (team-agreed system reset)
//   clear : synchronous, active-high soft reset (abort the current message)
// =============================================================================

module sha256_input_buffer #(
    parameter DATA_WIDTH       = 128,   // beat width: 32, 64, 128, 256 or 512
    parameter LITTLE_ENDIAN_IN = 0      // 1 = byte 0 in data_in[7:0] (AXI DMA)
)(
    input  wire                     clk,
    input  wire                     rst,
    input  wire                     clear,

    // ---------------- input stream (from testbench / DMA) -------------------
    input  wire [DATA_WIDTH-1:0]    data_in,
    input  wire [DATA_WIDTH/8-1:0]  data_keep,
    input  wire                     data_valid,
    input  wire                     data_last,
    output wire                     data_ready,

    // ---------------- block output (to padding stage) -----------------------
    output reg  [511:0]             block_out,
    output reg  [6:0]               block_bytes,    // 0..64
    output reg                      block_last,
    output wire [63:0]              msg_len_bits,
    output reg                      block_valid,
    input  wire                     block_ready,

    // ---------------- status ------------------------------------------------
    output wire                     busy,           // a message is in progress
    output reg                      protocol_error  // sticky until rst / clear
);

    // -------------------------------------------------------------------------
    // Derived parameters
    // -------------------------------------------------------------------------
    localparam BYTES_PER_BEAT  = DATA_WIDTH / 8;
    localparam BEATS_PER_BLOCK = 512 / DATA_WIDTH;
    localparam SLOT_W          = (BEATS_PER_BLOCK > 1) ? $clog2(BEATS_PER_BLOCK) : 1;
    localparam CNT_W           = $clog2(BYTES_PER_BEAT + 1);

    // Elaboration-time parameter check
    initial begin
        if ((DATA_WIDTH % 32) != 0 || (512 % DATA_WIDTH) != 0 || DATA_WIDTH > 512) begin
            $display("ERROR: sha256_input_buffer DATA_WIDTH=%0d must be 32/64/128/256/512",
                     DATA_WIDTH);
            $finish;
        end
    end

    // -------------------------------------------------------------------------
    // 1. Normalise byte order -> first byte at the MSB side of the beat
    // -------------------------------------------------------------------------
    reg [DATA_WIDTH-1:0]     beat_data;
    reg [BYTES_PER_BEAT-1:0] beat_keep;   // beat_keep[BYTES_PER_BEAT-1] = first byte
    integer b;

    always @(*) begin
        if (LITTLE_ENDIAN_IN) begin
            for (b = 0; b < BYTES_PER_BEAT; b = b + 1) begin
                beat_data[DATA_WIDTH-1-8*b -: 8] = data_in[8*b +: 8];
                beat_keep[BYTES_PER_BEAT-1-b]    = data_keep[b];
            end
        end else begin
            beat_data = data_in;
            beat_keep = data_keep;
        end
    end

    // -------------------------------------------------------------------------
    // 2. Mask invalid bytes to zero and count valid bytes
    // -------------------------------------------------------------------------
    reg [DATA_WIDTH-1:0] beat_masked;
    reg [CNT_W-1:0]      beat_count;
    integer k;

    always @(*) begin
        beat_count = {CNT_W{1'b0}};
        for (k = 0; k < BYTES_PER_BEAT; k = k + 1) begin
            beat_masked[8*k +: 8] = beat_keep[k] ? beat_data[8*k +: 8] : 8'h00;
            beat_count            = beat_count + beat_keep[k];
        end
    end

    // Keep must look like 1..10..0 (valid bytes contiguous from the first byte):
    // its inverse is 0..01..1, and x & (x+1) == 0 holds only for that shape.
    wire [BYTES_PER_BEAT-1:0] keep_inv       = ~beat_keep;
    wire                      keep_contig    = ((keep_inv & (keep_inv + 1'b1)) == 0);
    wire                      keep_full      = &beat_keep;
    wire                      beat_violation = data_last ? ~keep_contig : ~keep_full;

    // -------------------------------------------------------------------------
    // 3. Block assembly
    // -------------------------------------------------------------------------
    reg [SLOT_W-1:0] slot;            // which DATA_WIDTH slot of the block is next
    reg [60:0]       msg_len_bytes;   // running message length in bytes
    reg              in_message;      // at least one beat of a message received
    integer          s;               // slot loop index

    wire beat_accept  = data_valid && data_ready;
    wire block_accept = block_valid && block_ready;

    assign data_ready   = ~block_valid & ~rst & ~clear;
    assign msg_len_bits = {msg_len_bytes, 3'b000};
    assign busy         = in_message | block_valid;

    always @(posedge clk) begin
        if (rst || clear) begin
            block_out      <= 512'b0;
            block_bytes    <= 7'd0;
            block_last     <= 1'b0;
            block_valid    <= 1'b0;
            slot           <= {SLOT_W{1'b0}};
            msg_len_bytes  <= 61'd0;
            in_message     <= 1'b0;
            protocol_error <= 1'b0;
        end else begin
            // ---- downstream took the block: empty the buffer -------------
            if (block_accept) begin
                block_valid <= 1'b0;
                block_out   <= 512'b0;     // unused slots of next block read as 0
                block_bytes <= 7'd0;
                block_last  <= 1'b0;
                slot        <= {SLOT_W{1'b0}};
                if (block_last) begin      // message finished -> ready for next one
                    msg_len_bytes <= 61'd0;
                    in_message    <= 1'b0;
                end
            end

            // ---- accept one beat into the current slot -------------------
            // (data_ready = ~block_valid, so this never overlaps block_accept)
            if (beat_accept) begin
                // Write the beat into its slot. A decoded write (one enable per
                // slot) is used instead of block_out[511 - slot*DATA_WIDTH ...]
                // because a variable index synthesises into a large shifter.
                for (s = 0; s < BEATS_PER_BLOCK; s = s + 1)
                    if (slot == s)
                        block_out[511 - s*DATA_WIDTH -: DATA_WIDTH] <= beat_masked;
                block_bytes   <= block_bytes + beat_count;
                msg_len_bytes <= msg_len_bytes + beat_count;
                in_message    <= 1'b1;

                if (beat_violation)
                    protocol_error <= 1'b1;

                // Block is complete when it is full or the message ends
                if (data_last || slot == BEATS_PER_BLOCK - 1) begin
                    block_valid <= 1'b1;
                    block_last  <= data_last;
                end else begin
                    slot <= slot + 1'b1;
                end
            end
        end
    end

endmodule
