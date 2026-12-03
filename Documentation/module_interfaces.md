# SHA-256 Core — Module Interfaces

All modules: single clock `clk`; `rst` = synchronous, active-high;
`clear` = synchronous soft reset. Buses of 8 words are ordered word0 in [255:224].

## sha256_top (external interface)
Parameters: `DATA_WIDTH = 128`, `LITTLE_ENDIAN_IN = 0`

| Signal | Dir | Width | Description |
|---|---|---|---|
| clk, rst, clear | in | 1 | clock, reset, abort |
| data_in | in | DATA_WIDTH | message bytes (16 per beat) |
| data_keep | in | DATA_WIDTH/8 | valid bytes of the beat (only last beat may be partial) |
| data_valid | in | 1 | beat is valid |
| data_last | in | 1 | final beat of the message |
| data_ready | out | 1 | core accepts the beat |
| digest_out | out | 256 | SHA-256 digest {H0..H7} |
| digest_valid | out | 1 | digest is ready, held until accepted |
| digest_ready | in | 1 | receiver takes the digest |
| busy | out | 1 | a message is being processed |
| done | out | 1 | 1-cycle: digest accepted |
| protocol_error | out | 1 | sticky: bad `data_keep` pattern |

Rules: a beat transfers when `data_valid && data_ready`.
Empty message = one beat with `data_last = 1`, `data_keep = 0`.

## sha256_input_buffer
| Signal | Dir | Width | Description |
|---|---|---|---|
| data_in / keep / valid / last | in | — | input stream (as top) |
| data_ready | out | 1 | buffer can take a beat |
| block_out | out | 512 | message bytes, unused bytes = 0 |
| block_bytes | out | 7 | real bytes in block (0..64) |
| block_last | out | 1 | block contains end of message |
| msg_len_bits | out | 64 | total length in bits |
| block_valid / block_ready | out / in | 1 | block handshake |
| busy, protocol_error | out | 1 | status |

## sha256_padding
| Signal | Dir | Width | Description |
|---|---|---|---|
| in_block, in_bytes, in_last, in_len_bits | in | 512/7/1/64 | from input buffer |
| in_valid / in_ready | in / out | 1 | input handshake |
| out_block | out | 512 | padded block |
| out_last | out | 1 | final block of message |
| out_valid / out_ready | out / in | 1 | output handshake |

## sha256_controller
| Signal | Dir | Description |
|---|---|---|
| blk_valid, blk_last / blk_ready | in / out | padded block handshake |
| comp_start / comp_done | out / in | start 64 rounds / rounds finished |
| hash_init, hash_load | out | load IV / store new hash |
| digest_valid / digest_ready | out / in | digest handshake |
| busy | out | message in progress |

## sha256_compression
| Signal | Dir | Width | Description |
|---|---|---|---|
| start | in | 1 | pulse; sampled when busy = 0 |
| block | in | 512 | padded block |
| hash_in | in | 256 | current H0..H7 |
| busy | out | 1 | rounds running |
| done | out | 1 | 1-cycle pulse after round 63 |
| working | out | 256 | A..H after round 63 (held) |

## sha256_message_schedule
| Signal | Dir | Width | Description |
|---|---|---|---|
| load | in | 1 | copy W0..W15 from block |
| advance | in | 1 | next round |
| block | in | 512 | padded block |
| wt | out | 32 | W for current round |

## Small modules
| Module | Inputs | Output | Function |
|---|---|---|---|
| sha256_block_parser | block[511:0] | w0..w15 | split block into 16 words |
| sha256_round | state_in[255:0], k, w | state_out[255:0] | one round |
| sha256_constants | round[5:0] | k[31:0] | K table |
| sha256_initial_hash | — | iv[255:0] | H0..H7 initial values |
| sha256_registers | init, load, iv, hash_in | hash_out, h0..h7 | hash state |
| sha256_hash_update | hash_old, working | hash_new | H + A..H |
| sha256_ch | x, y, z | ch | (x&y)^(~x&z) |
| sha256_maj | x, y, z | maj | (x&y)^(x&z)^(y&z) |
| sha256_big_sigma0/1 | x | y | Σ0: ROTR 2,13,22 · Σ1: ROTR 6,11,25 |
| sha256_small_sigma0/1 | x | y | σ0: ROTR 7,18 SHR 3 · σ1: ROTR 17,19 SHR 10 |
