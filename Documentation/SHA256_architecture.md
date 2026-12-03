# SHA-256 Core — Architecture

Biometric E-Passport Crypto Node · Member 1 (SHA-256)

## 1. Purpose
Takes the biometric message as a 128-bit input stream and returns the
standard 256-bit SHA-256 digest (FIPS 180-4). The digest goes to the
supervisory FSM, which passes it on to AES-128.

## 2. Datapath

```
data stream (128-bit beats: valid / ready / last / keep)
   │
   ▼
sha256_input_buffer   beats → 512-bit blocks, counts message length
   │  block, block_bytes, block_last, msg_len_bits
   ▼
sha256_padding        0x80 + zeros + 64-bit length; extra block if needed
   │  padded block, last
   ▼
sha256_controller ──► sha256_compression (64 rounds, 1 round / clock)
   │                     ├─ sha256_message_schedule (+ block_parser, small sigmas)
   │                     ├─ sha256_constants (K0..K63)
   │                     └─ sha256_round (Ch, Maj, Σ0, Σ1)
   │
   ├──► sha256_hash_update   H0..H7 + A..H
   └──► sha256_registers     H0..H7 (IV from sha256_initial_hash)
                               │
                               ▼
                          digest_out [255:0] + digest_valid / digest_ready
```

## 3. Design decisions

| Decision | Choice | Reason |
|---|---|---|
| Input width | 128 bits (parameter `DATA_WIDTH`) | Project statement: "In: 128-bit blocks" |
| Input protocol | AXI4-Stream style (valid/ready/last/keep) | Connects directly to AXI DMA later |
| Message length | Counted in hardware (64-bit) | Length is not known in advance |
| Buffering | One 512-bit block at a time | Message never stored whole; works for any length |
| Padding | Only on the last block, streaming | No large buffers; adds extra block when needed |
| Round architecture | Iterative (folded): 1 round reused 64× | Meets the 40 % LUT limit (WP2) |
| Message schedule | Rolling 16-word window | 512 FFs instead of 2048 |
| Digest output | valid/ready handshake | Digest held stable until captured (no 1-cycle pulse assumed) |
| Reset | Synchronous, active-high `rst` + soft `clear` | Team-agreed; invert Zynq `aresetn` at top level |

## 4. Controller FSM (`sha256_controller`)

| State | Action |
|---|---|
| IDLE | Wait for a padded block |
| INIT | First block of a message: H0..H7 ← IV |
| LOAD | Accept block, pulse `comp_start` |
| COMPRESS | Wait 64 rounds (`comp_done`) |
| UPDATE | H0..H7 ← H0..H7 + A..H; last block → DONE, else → IDLE |
| DONE | `digest_valid = 1` until `digest_ready` |

## 5. Byte and bit order
- SHA-256 is big-endian: message byte 0 → `block[511:504]`, W0 = `block[511:480]`.
- `LITTLE_ENDIAN_IN = 1` accepts the AXI DMA convention (byte 0 in `data_in[7:0]`).
- `digest_out = {H0, …, H7}` — same order as the standard hex string
  (`"abc"` → `ba7816bf…15ad`, `ba` = `digest_out[255:248]`).
- For AES: block 1 = `digest_out[255:128]`, block 2 = `digest_out[127:0]`.

## 6. Performance (simulation, 128-bit input)
- About 69 clock cycles per 512-bit block (65 for compression + control).
- First block of a message: +1 cycle (IV load).
- Example: 1000-byte message = 16 blocks ≈ 1104 cycles.
- At 100 MHz: about 7.4 µs per 64 bytes → ≈ 740 Mbit/s.
  (The real clock frequency must be confirmed from the Vivado timing report.)

## 7. Resource estimate
Yosys `synth_xilinx` (xc7) estimate for `sha256_top`: **≈ 2,470 LUTs, ≈ 1,580 FFs, 122 CARRY4**.
On the XC7Z020 (53,200 LUTs) that is ≈ 4.6 % of LUTs — well inside the 40 % limit.
Confirm with the Vivado utilization report; Vivado numbers will differ slightly.
