// =============================================================================
// sha256_controller.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   Internal FSM of the SHA-256 core. Sequences, for every padded block:
//     (new message?) load IV -> start compression -> wait 64 rounds
//     -> add result to H0..H7 -> next block, or report the final digest.
//
// STATES
//   IDLE     : wait for a padded block (blk_valid)
//   INIT     : first block of a new message -> load IV into H0..H7
//   LOAD     : take the block (blk_ready = 1) and pulse comp_start
//   COMPRESS : wait for comp_done (64 rounds)
//   UPDATE   : hash_load = 1 -> H0..H7 = H0..H7 + A..H
//              last block ? DONE : IDLE
//   DONE     : digest_valid = 1, wait for digest_ready (handshake)
//
// DIGEST HANDSHAKE
//   digest_valid stays high (and the digest stays stable) until the
//   receiver sets digest_ready. No one-cycle pulse is assumed.
//
// RESET
//   rst / clear : synchronous, active-high.
// =============================================================================

module sha256_controller (
    input  wire clk,
    input  wire rst,
    input  wire clear,

    // ---------------- from / to padding ------------------------------------
    input  wire blk_valid,
    input  wire blk_last,
    output reg  blk_ready,

    // ---------------- to / from compression --------------------------------
    output reg  comp_start,
    input  wire comp_done,

    // ---------------- to hash registers ------------------------------------
    output reg  hash_init,
    output reg  hash_load,

    // ---------------- digest output handshake ------------------------------
    output reg  digest_valid,
    input  wire digest_ready,

    // ---------------- status -----------------------------------------------
    output wire busy
);

    localparam [2:0] S_IDLE     = 3'd0,
                     S_INIT     = 3'd1,
                     S_LOAD     = 3'd2,
                     S_COMPRESS = 3'd3,
                     S_UPDATE   = 3'd4,
                     S_DONE     = 3'd5;

    reg [2:0] state, next_state;
    reg       new_msg;      // next block is the first block of a message
    reg       is_last;      // block being compressed is the final one

    // ---------------- next state --------------------------------------------
    always @(*) begin
        next_state = state;
        case (state)
            S_IDLE:     if (blk_valid)    next_state = new_msg ? S_INIT : S_LOAD;
            S_INIT:                       next_state = S_LOAD;
            S_LOAD:                       next_state = S_COMPRESS;
            S_COMPRESS: if (comp_done)    next_state = S_UPDATE;
            S_UPDATE:                     next_state = is_last ? S_DONE : S_IDLE;
            S_DONE:     if (digest_ready) next_state = S_IDLE;
            default:                      next_state = S_IDLE;
        endcase
    end

    // ---------------- outputs (Moore) ---------------------------------------
    always @(*) begin
        blk_ready    = (state == S_LOAD);
        comp_start   = (state == S_LOAD);
        hash_init    = (state == S_INIT);
        hash_load    = (state == S_UPDATE);
        digest_valid = (state == S_DONE);
    end

    // ---------------- registers ---------------------------------------------
    always @(posedge clk) begin
        if (rst || clear) begin
            state   <= S_IDLE;
            new_msg <= 1'b1;
            is_last <= 1'b0;
        end else begin
            state <= next_state;

            if (state == S_LOAD)                     // remember if final block
                is_last <= blk_last;

            if (state == S_INIT)                     // message has started
                new_msg <= 1'b0;

            if (state == S_DONE && digest_ready)     // message finished
                new_msg <= 1'b1;
        end
    end

    assign busy = (state != S_IDLE) || !new_msg;

endmodule
