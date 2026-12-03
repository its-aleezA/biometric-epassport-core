# SHA-256 Core — Verification Results

Simulator: Icarus Verilog 12 (the same testbenches run in Vivado xsim).
Reference: Python `hashlib` (`Simulation/gen_test_vectors.py`).

## Unit tests

| Testbench | What it checks | Result |
|---|---|---|
| sha256_input_buffer_tb | 1-beat and 2-beat messages → block, byte count, length | correct |
| sha256_padding_tb | pass-through, "abc", empty, 56 B and 64 B (extra block) | PASSED (7/7 blocks) |
| sha256_schedule_tb | W0..W63 for "abc" | PASSED (64/64 words) |
| sha256_round_tb | rounds 0 and 1 for "abc" from IV | PASSED |
| sha256_compression_tb | "abc" (1 block), NIST 448-bit (2 blocks, H chaining) | PASSED, 65 cycles/block |

## System test — sha256_top_tb
Random idle gaps on the input stream and random delays on `digest_ready`.
Also passes with `LITTLE_ENDIAN_IN = 1` (AXI DMA byte order).

```
PASS  empty                            0 bytes     71 cycles  e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
PASS  abc                              3 bytes     77 cycles  ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
PASS  hello                            5 bytes     73 cycles  2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824
PASS  1 byte                           1 bytes     73 cycles  ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb
PASS  NIST 448-bit                    56 bytes    151 cycles  248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1
PASS  55 bytes (max 1 block)          55 bytes     82 cycles  9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318
PASS  56 bytes (2 blocks)             56 bytes    152 cycles  b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a
PASS  63 bytes                        63 bytes    149 cycles  7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34
PASS  64 bytes (exact block)          64 bytes    150 cycles  ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb
PASS  65 bytes                        65 bytes    150 cycles  635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0
PASS  119 bytes                      119 bytes    156 cycles  da18797ed7c3a777f0847f429724a2d8cd5138e6ed2895c3fa1a6d39d18f7ec6
PASS  120 bytes                      120 bytes    224 cycles  f52b23db1fbb6ded89ef42a23ce0c8922c45f25c50b568a93bf1c075420bbb7c
PASS  quick brown fox                 43 bytes     82 cycles  d7a8fbb307d7809469ca9abcb0082e4f8d5651e46d3cdb762d02d0bf37c9e592
PASS  200 bytes pattern              200 bytes    286 cycles  2c7e18c942ef065b526a2d4e5546283749cd3ddfb51d8fc71f42717363685f46
PASS  1000 bytes biometric-like     1000 bytes   1104 cycles  2067ac3b7d6635c892d1f9f53ea333b656d90f311850f620c6105e6534725b33
SHA-256 TOP: 15 passed, 0 failed
```

Covered: empty message, padding boundary (55/56 bytes), exact block (64),
two-block boundary (119/120), multi-block (up to 16 blocks), back-to-back messages.

## How to run (Vivado)
1. Add all files in `RTL/` as Design Sources.
2. Add the testbench as a Simulation Source and set it as top.
3. Run Behavioral Simulation; results print in the Tcl console.

## How to run (Icarus Verilog)
```
iverilog -g2005 -o sim RTL/*.v Testbench/sha256_top_tb.v
vvp sim
```
