// =============================================================================
// sha256_compression.v
// Biometric E-Passport Crypto Node — SHA-256 subsystem
//
// PURPOSE
//   Compresses ONE 512-bit block: runs the 64 SHA-256 rounds on the working
//   registers A..H, starting from the current hash state.
//   The result (A..H after round 63) goes to sha256_hash_update, which adds
//   it to H0..H7.
//
// ARCHITECTURE: iterative (folded)
//   One sha256_round instance is reused 64 times -> 1 round per clock.
//   Latency: 64 clock cycles per block (+1 to start).
//   This keeps the LUT count low (project limit: 40 % of LUTs).
//
// CONTAINS
//   - working registers A..H (8 x 32-bit)
//   - round counter (0..63)
//   - sha256_message_schedule  (W_t)
//   - sha256_constants         (K_t)
//   - sha256_round             (round logic)
//
// HANDSHAKE
//   start  : 1-cycle pulse, accepted only when busy = 0.
//            block and hash_in are sampled on that clock edge.
//   busy   : high while the 64 rounds run.
//   done   : 1-cycle pulse when the rounds are finished.
//   working: final A..H, held stable after done until the next start.
//
// RESET
//   rst / clear : synchronous, active-high.
// =============================================================================

module sha256_compression (
    input  wire         clk,
    input  wire         rst,
    input  wire         clear,

    input  wire         start,
    input  wire [511:0] block,      // padded block
    input  wire [255:0] hash_in,    // current {H0..H7}

    output reg          busy,
    output reg          done,
    output wire [255:0] working     // {A..H} after round 63
);

    reg  [255:0] state;             // working registers {A..H}
    reg  [5:0]   round;             // 0..63

    wire         accept = start && !busy;

    // ---------------- message schedule --------------------------------------
    wire [31:0] wt;
    sha256_message_schedule u_sched (
        .clk    (clk),
        .load   (accept),
        .advance(busy),
        .block  (block),
        .wt     (wt)
    );

    // ---------------- round constant ----------------------------------------
    wire [31:0] kt;
    sha256_constants u_k (
        .round(round),
        .k    (kt)
    );

    // ---------------- one round ---------------------------------------------
    wire [255:0] state_next;
    sha256_round u_round (
        .state_in (state),
        .k        (kt),
        .w        (wt),
        .state_out(state_next)
    );

    // ---------------- control -----------------------------------------------
    always @(posedge clk) begin
        if (rst || clear) begin
            state <= 256'd0;
            round <= 6'd0;
            busy  <= 1'b0;
            done  <= 1'b0;
        end else begin
            done <= 1'b0;

            if (accept) begin
                state <= hash_in;          // A..H = H0..H7
                round <= 6'd0;
                busy  <= 1'b1;
            end else if (busy) begin
                state <= state_next;
                round <= round + 6'd1;
                if (round == 6'd63) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end
            end
        end
    end

    assign working = state;

endmodule
