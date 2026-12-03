// Supervisory FSM: PS regs -> SHA-256 -> capture digest -> AES-128 (2 blocks) -> result
// Digest ordering (frozen here): AES block 1 = digest[255:128], block 2 = digest[127:0]
// result = {ct_block1, ct_block2}
module crypto_controller #(
    parameter TIMEOUT        = 24'd10_000_000, // clocks per wait state before ERROR
    parameter KEEP_MSB_FIRST = 1               // 1: message byte0 <-> data_keep[15] (matches data_in[127:120]); CONFIRM vs sha256_input_buffer
)(
    input  wire         clk,
    input  wire         rst_n,
    // command side (from register file)
    input  wire         cmd_start,       // 1-cycle pulse: begin a new message
    input  wire         cmd_push,        // 1-cycle pulse: blk_data is valid, send to SHA
    input  wire         cmd_last,        // level, sampled with cmd_push: this is the final block
    input  wire         cmd_key_load,    // 1-cycle pulse: load key into AES
    input  wire [127:0] blk_data,
    input  wire [4:0]   last_bytes,      // valid bytes (0..16) in the final block
    input  wire [127:0] key_in,
    output reg          st_busy,
    output reg          st_done,         // sticky, cleared by cmd_start
    output reg          st_error,        // sticky, cleared by cmd_start
    output wire         st_need_block,   // PS may push a block now
    output wire         st_key_ready,
    output reg  [255:0] result,
    // SHA-256 side
    output reg          sha_clear,
    output reg  [127:0] sha_data,
    output reg  [15:0]  sha_keep,
    output reg          sha_data_valid,
    input  wire         sha_data_ready,
    output reg          sha_last,
    input  wire         sha_digest_valid,
    output wire         sha_digest_ready,
    input  wire [255:0] sha_digest,
    input  wire         sha_perr,
    // AES-128 side
    output reg          aes_key_load,
    output wire [127:0] aes_key,
    input  wire         aes_key_ready,
    output reg          aes_start,
    output reg  [127:0] aes_pt,
    input  wire         aes_ready,
    input  wire         aes_valid,
    input  wire [127:0] aes_ct
);
    localparam [3:0]
        S_IDLE=0, S_KEYLOAD=1, S_KEYWAIT=2, S_CLEAR=3, S_WAIT_BLK=4, S_SEND_BLK=5,
        S_WAIT_SHA=6, S_AES1_GO=7, S_AES1_WAIT=8, S_AES2_GO=9, S_AES2_WAIT=10,
        S_DONE=11, S_ERR=12;

    reg [3:0]   state;
    reg [255:0] digest_r;
    reg [127:0] ct1;
    reg [127:0] key_r;
    reg         key_valid;      // a key has been loaded and expanded
    reg         last_r;
    reg [23:0]  tmo;
    reg [1:0]   kdly;

    assign aes_key       = key_r;
    assign st_key_ready  = key_valid & aes_key_ready;
    assign st_need_block = (state == S_WAIT_BLK);

    wire tmo_hit = (tmo == TIMEOUT);
    assign sha_digest_ready = (state == S_WAIT_SHA);   // digest captured on valid&&ready

    function [15:0] keep_mask(input [4:0] n);
        reg [31:0] m;
        begin
            if (KEEP_MSB_FIRST) begin m = 32'h0000FFFF >> n; keep_mask = ~m[15:0]; end
            else begin m = (32'h1 << n) - 1; keep_mask = m[15:0]; end
        end
    endfunction

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE; st_busy <= 0; st_done <= 0; st_error <= 0;
            sha_clear <= 0; sha_data_valid <= 0; sha_last <= 0; sha_data <= 0; sha_keep <= 0;
            aes_key_load <= 0; aes_start <= 0; aes_pt <= 0;
            digest_r <= 0; ct1 <= 0; result <= 0; key_r <= 0; key_valid <= 0;
            last_r <= 0; tmo <= 0; kdly <= 0;
        end else begin
            // default pulses
            sha_clear <= 0; aes_key_load <= 0; aes_start <= 0;
            tmo <= (state == S_IDLE || state == S_DONE || state == S_ERR) ? 24'd0 : tmo + 1'b1;

            case (state)
            S_IDLE: begin
                st_busy <= 0;
                if (cmd_key_load) begin
                    key_r <= key_in; key_valid <= 0; st_busy <= 1;
                    state <= S_KEYLOAD;
                end else if (cmd_start) begin
                    st_done <= 0; st_error <= 0;
                    if (!key_valid) begin st_error <= 1; state <= S_ERR; end // no key loaded
                    else begin
                        st_busy <= 1;
                        state <= S_CLEAR;
                    end
                end
            end
            // ---- key provisioning (AES key stays loaded across messages) ----
            S_KEYLOAD: begin
                aes_key_load <= 1; kdly <= 0; state <= S_KEYWAIT;
            end
            S_KEYWAIT: begin
                kdly <= kdly + 1'b1;                      // let key_ready drop first
                if (kdly == 2'd3 && aes_key_ready) begin key_valid <= 1; state <= S_IDLE; end
                else if (tmo_hit) begin st_error <= 1; state <= S_ERR; end
            end
            // ---- SHA-256 ----
            S_CLEAR: begin                                 // soft-clear SHA (also clears protocol_error)
                sha_clear <= 1; state <= S_WAIT_BLK;
            end
            S_WAIT_BLK: begin                              // PS pushes 128-bit blocks
                tmo <= 24'd0;                              // PS-paced: no timeout here
                if (cmd_push) begin
                    sha_data <= blk_data; last_r <= cmd_last; sha_last <= cmd_last;
                    sha_keep <= cmd_last ? keep_mask(last_bytes) : 16'hFFFF;
                    sha_data_valid <= 1; state <= S_SEND_BLK;
                end
            end
            S_SEND_BLK: begin                              // hold valid until SHA accepts
                if (sha_data_valid && sha_data_ready) begin
                    sha_data_valid <= 0; sha_last <= 0;
                    state <= last_r ? S_WAIT_SHA : S_WAIT_BLK;
                end else if (tmo_hit || sha_perr) begin st_error <= 1; sha_data_valid <= 0; sha_last <= 0; sha_clear <= 1; state <= S_ERR; end
            end
            S_WAIT_SHA: begin                              // CAPTURE_HASH on done
                if (sha_digest_valid) begin digest_r <= sha_digest; state <= S_AES1_GO; end
                else if (tmo_hit) begin st_error <= 1; state <= S_ERR; end
            end
            // ---- AES block 1 / block 2 ----
            S_AES1_GO: if (aes_ready) begin
                aes_pt <= digest_r[255:128]; aes_start <= 1; tmo <= 0; state <= S_AES1_WAIT;
            end else if (tmo_hit) begin st_error <= 1; state <= S_ERR; end
            S_AES1_WAIT: begin
                if (aes_valid) begin ct1 <= aes_ct; tmo <= 0; state <= S_AES2_GO; end
                else if (tmo_hit) begin st_error <= 1; state <= S_ERR; end
            end
            S_AES2_GO: if (aes_ready) begin
                aes_pt <= digest_r[127:0]; aes_start <= 1; tmo <= 0; state <= S_AES2_WAIT;
            end else if (tmo_hit) begin st_error <= 1; state <= S_ERR; end
            S_AES2_WAIT: begin
                if (aes_valid) begin result <= {ct1, aes_ct}; state <= S_DONE; end
                else if (tmo_hit) begin st_error <= 1; state <= S_ERR; end
            end
            S_DONE: begin st_done <= 1; st_busy <= 0; state <= S_IDLE; end
            S_ERR:  begin st_busy <= 0; state <= S_IDLE; end   // st_error stays sticky
            default: state <= S_IDLE;
            endcase
        end
    end
endmodule
