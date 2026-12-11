# Integration — Supervisory FSM, AXI4-Lite Wrapper and Top Level

Biometric E-Passport Crypto Node (Project 11) · Integration part

This folder joins the **SHA-256 core** (`RTL/`) and the **pipelined AES-128 core** (`aes*.v` in the repo root) into one IP block that a Zynq PS can drive over AXI4-Lite. It contains the supervisory FSM that hands the SHA-256 digest to AES, the register interface, the top level, a system testbench and a bare-metal driver.

```
 PS (ARM) ──AXI4-Lite──► crypto_axil_regs ──► crypto_controller ──► sha256_top
                                                    │                  │ digest (256 b)
                                                    │◄─────────────────┘
                                                    └──► aes128_top  (2 × 128-bit blocks)
                                     result[255:0] = { AES(digest[255:128]), AES(digest[127:0]) }
```

## 1. Files

| Path | Purpose |
|---|---|
| `RTL/crypto_top.v` | Top level: registers + controller + `sha256_top` + `aes128_top`; `irq = done \| error` |
| `RTL/crypto_controller.v` | Supervisory FSM (SHA → capture digest → AES block 1 → AES block 2) |
| `RTL/crypto_axil_regs.v` | AXI4-Lite slave register file (32-bit, 7-bit address) |
| `Testbench/crypto_system_tb.v` | System testbench driving the AXI4-Lite port |
| `Testbench/mocks.v` | Behavioural stand-ins for SHA/AES, **only for `-DMOCK_CORES` runs** |
| `Software/main.c` | Vitis bare-metal driver (key load, streaming a message, reading the result) |
| `Software/ref_check.py` | Software reference: `AES-128-ECB(key, SHA-256(msg))` |
| `run_sim.sh` | Icarus Verilog runner (`./Integration/run_sim.sh [mock]`, from repo root, Git Bash) |

## 2. How the handoff works

1. The PS loads a 128-bit key once. It stays loaded between messages.
2. The PS starts a message and pushes it as 128-bit blocks. The controller forwards each block to the SHA-256 core with `data_valid / data_last / data_keep` and holds it until `data_ready`.
3. When the SHA core raises `digest_valid`, the controller captures the 256-bit digest and acknowledges it with `digest_ready`.
4. The controller encrypts `digest[255:128]` as AES block 1 and `digest[127:0]` as AES block 2, each when `aes_ready` is high.
5. `result = {ct1, ct2}` is stored, `done` is set and `irq` goes high.

Byte order is big-endian throughout. The digest uses the standard hex-string order (`ba7816bf…15ad` for `"abc"`, with `ba` in `digest_out[255:248]`).

### Controller states

| State | Action |
|---|---|
| `S_IDLE` | Wait for `key_load` or `start`. `start` without a loaded key sets `error` |
| `S_KEYLOAD`, `S_KEYWAIT` | Pulse `aes_key_load`, wait for `aes_key_ready` (after letting it drop first) |
| `S_CLEAR` | One `sha_clear` pulse (also clears the SHA sticky `protocol_error`) |
| `S_WAIT_BLK` | Wait for the PS to push a block (no timeout; PS-paced) |
| `S_SEND_BLK` | Hold the block on the SHA input until accepted; abort on SHA `protocol_error` or timeout |
| `S_WAIT_SHA` | `digest_ready` is high; capture the digest on `digest_valid` |
| `S_AES1_GO / WAIT`, `S_AES2_GO / WAIT` | Start each AES block when ready, wait for `valid` |
| `S_DONE` | Set `done`, return to idle |
| `S_ERR` | Clear `busy`, keep `error` sticky until the next `start` |

Every wait state except `S_WAIT_BLK` has a watchdog (`TIMEOUT`, default 10 000 000 clocks). A timeout sets `error`.

## 3. Register map (AXI4-Lite, 32-bit)

Multi-word fields are **most-significant word first**: word 0 holds the top 32 bits, so writing or reading the words in order matches the hex string. For example key `000102…0f` is written as `0x00010203, 0x04050607, 0x08090a0b, 0x0c0d0e0f`.

| Offset | Name | Access | Description |
|---|---|---|---|
| `0x00` | CTRL | W (R: bit 2) | bit0 `start` (pulse) · bit1 `push` (pulse) · bit2 `last` · bit3 `key_load` (pulse) |
| `0x04` | STATUS | R | bit0 `busy` · bit1 `done` (sticky, cleared by `start`) · bit2 `error` (sticky, cleared by `start`) · bit3 `need_block` · bit4 `key_ready` |
| `0x08` | LAST_BYTES | R/W | Valid bytes (0–16) in the final block. `0` = empty message |
| `0x0C` | reserved | R | reads 0 |
| `0x10–0x1C` | KEY[0..3] | R/W | 128-bit AES key |
| `0x20–0x2C` | BLOCK[0..3] | R/W | 128-bit message block to push |
| `0x30–0x4C` | RESULT[0..7] | R | 256-bit result `{ct1, ct2}` |

`last` is sampled together with `push`, so write `push | last` (`0x6`) in a single CTRL write for the final block. Any CTRL write overwrites the stored `last` bit with bit 2 of the written value.

### Programming sequence

```
write KEY[0..3]
write CTRL = 0x8                 # key_load
poll  STATUS.key_ready

write LAST_BYTES = bytes in final block (len==0 → 0)
write CTRL = 0x1                 # start
for each 16-byte block:
    poll  STATUS.need_block
    write BLOCK[0..3]
    write CTRL = 0x2             # push   (0x6 for the final block)
poll  STATUS.done  (or error)
read  RESULT[0..7]
```

`Software/main.c` implements this sequence (`load_key()` and `crypto_run()`). Set `CRYPTO_BASE` to the address in the Vivado Address Editor.

## 4. Interfaces used on the two cores

**SHA-256 (`sha256_top`, `DATA_WIDTH=128`, `LITTLE_ENDIAN_IN=0`)**: `clk, rst (active-high), clear, data_in, data_keep, data_valid, data_last, data_ready, digest_out, digest_valid, digest_ready, busy, done, protocol_error`. The SHA core counts the message length and pads in hardware, so no length is passed in.

**AES-128 (`aes128_top`)**: `clk, reset (active-high), key_load, key, key_ready, start, plaintext, ready, busy, valid, done, ciphertext`.

`aresetn` from the Zynq is inverted once in `crypto_top.v` for both cores.

`data_keep` for a partial final block is built from `LAST_BYTES` by `keep_mask()` in the controller. The parameter `KEEP_MSB_FIRST = 1` means message byte 0 corresponds to `data_keep[15]`, matching `data_in[127:120]`. This was verified against the real core with a 3-byte message; a different bit order would give a wrong digest for lengths that are not a multiple of 16.

## 5. Verification

| Test | Command | Result |
|---|---|---|
| System test, mock cores (logic only) | `./Integration/run_sim.sh mock` | PASS |
| System test, real SHA + AES, Vivado 2019.1 xsim | Run Behavioral Simulation, top = `crypto_system_tb` | **PASS** |

The real-core test loads key `000102030405060708090a0b0c0d0e0f`, hashes `"abc"` and compares with `AES-128-ECB(key, SHA-256("abc"))`:

```
result   = b92b29e0ac1832e951be04d75c5aee67c2d85083607de3e7cc68d1adeea0569c
expected = b92b29e0ac1832e951be04d75c5aee67c2d85083607de3e7cc68d1adeea0569c
PASS
```

A second message is then run without reloading the key, which confirms that the key stays loaded.

Regenerate the golden value with `python Software/ref_check.py "abc"` (needs `pip install pycryptodome`).

### Running in Vivado

1. Design sources: `Integration/RTL/*.v`, all of `RTL/*.v`, and `aes128_top.v`, `aes_addroundkey.v`, `aes_key_expand.v`, `aes_mixcolumns.v`, `aes_sbox.v`, `aes_shiftrows.v`, `aes_subbytes.v`.
2. Simulation source: `Integration/Testbench/crypto_system_tb.v` only. Do **not** add `mocks.v` or `aes128_tb.v`.
3. Set `crypto_system_tb` as top, set the simulation runtime to `-all`, and run behavioural simulation.

## 6. Synthesis results

Target in the project: `xc7z020clg400-3`, 100 MHz clock constraint, out-of-context synthesis and implementation of `crypto_top` (Vivado 2019.1, post-implementation).

| Resource | Used | Available | % | Limit |
|---|---|---|---|---|
| Slice LUTs | 11 365 | 53 200 | 21.4 % | 40 % |
| Slice registers | 6 192 | 106 400 | 5.8 % | |
| Block RAM | _TBD_ | 140 | _TBD_ | |
| DSP | _TBD_ | 220 | _TBD_ | |
| WNS @ 100 MHz | +2.551 ns | | | ≥ 0 |

Per-module LUTs / registers: AES-128 8 879 / 3 118, SHA-256 1 584 / 1 693, controller 767 / 1 080, AXI4-Lite registers 135 / 301.
The design is under the 40 % LUT budget with the pipelined AES. Block RAM and DSP counts are still to be read from the report. Confirm the part number against the actual ALINX XZ7C020 board.

## 7. Known limitations and open items

- **The PS moves data through AXI4-Lite registers, one 128-bit block at a time.** A full AXI4 memory-mapped master to PS DDR is not implemented. Whether AXI DMA with AXI4-Stream is acceptable, or the IP must be its own AXI4 master, is a question for the instructor. The SHA core's stream interface (`valid/ready/last/keep`) already matches AXI4-Stream, so a DMA path would connect to it directly.
- **The AES core is pipelined, not folded.** The assignment's area constraint asks for folded/iterative logic within 40 % of LUTs. The whole design uses 21.4 % of LUTs, so the budget is met, but confirm with the instructor that a pipelined AES is acceptable.
- The output is 256 bits (two AES blocks). The project statement says "128-bit ciphertext hash". Confirm which is required.
- Encryption is AES-128 in ECB mode over the two digest halves, as in the reference design. The key is provisioned by the PS and is not stored in hardware.
- One message at a time. `key_load` is only accepted when the controller is idle.
