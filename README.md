# Biometric E-Passport Crypto Node

Project 11 · Digital System Design · NUST

An FPGA secure-element pipeline that simulates the core of an e-passport. It takes a stream of 128-bit blocks of biometric data, computes the **SHA-256** digest, and immediately encrypts that digest with a **pipelined AES-128** core. A Zynq PS controls it over AXI4-Lite.

```
                                 ┌──────────────────────── crypto_top ───────────────────────┐
 PS (ARM) ◄──AXI4-Lite──► crypto_axil_regs ◄──► crypto_controller (supervisory FSM)          │
                                                   │                      │                  │
                                      128-bit beats│                      │2 × 128-bit       │
                                                   ▼                      ▼                  │
                                              sha256_top  ──digest──►  aes128_top            │
                                           (folded, 1 round/clk)    (11-stage pipeline)      │
                                 └───────────────────────────────────────────────────────────┘
                              result[255:0] = { AES(digest[255:128]), AES(digest[127:0]) }
```

## Problem statement

Design a dual-interface secure-element pipeline simulating an e-passport core. The system must intake a data stream, hash it using a SHA-256 scheduler, and immediately encrypt the hash digest using a pipelined AES-128 core.

- **In:** 128-bit blocks of plaintext biometric data
- **Out:** ciphertext hash
- **Interface:** AXI memory-mapped interface to the PS

Design constraints:
- **Area vs. speed:** fully unrolling AES and SHA is fastest but violates the area budget. The folded iterative logic must fit within **40 % of the FPGA's LUTs**.
- **Interdependence:** the SHA-256 output feeds the AES-128 core, and the supervisory FSM must synchronise the handoff between the two cryptographic domains.

## Repository layout

| Path | Contents |
|---|---|
| `aes128_top.v`, `aes_*.v` | Pipelined AES-128 subsystem (11 stages, sequential key expansion) |
| `aes128_tb.v` | AES testbench with two known-answer tests |
| `RTL/` | SHA-256 core (`sha256_top` and its submodules) |
| `Testbench/`, `Simulation/` | SHA-256 testbenches and test-vector generator |
| `Documentation/` | SHA-256 architecture, module interfaces, verification results |
| `Integration/` | Supervisory FSM, AXI4-Lite registers, top level, system testbench, Vitis driver. See [`Integration/README.md`](Integration/README.md) |

Git branches: `main` (AES-128), `SHA256` (SHA-256 core), `Ibrahim-Integration` (integration).

## Subsystems

### SHA-256 core (`RTL/`)
- Standard FIPS 180-4 SHA-256 with an iterative (folded) datapath: one round per clock, reused 64 times.
- 128-bit AXI4-Stream-style input (`valid / ready / last / keep`). The core counts the message length and pads in hardware, so messages of any length stream through one 512-bit block at a time.
- Digest is held on `digest_valid / digest_ready` until the receiver takes it.
- About 69 clocks per 512-bit block. A Yosys estimate gave ≈ 2 470 LUTs (≈ 4.6 % of an XC7Z020).
- Unit and system testbenches cover empty, 1, 3, 55, 56, 63, 64, 65, 119, 120, 200 and 1000-byte messages with random stalls (15/15 passing). See `Documentation/`.

### AES-128 core (`aes*.v`)
- Adapted from the open-source *Pipelined AES encryption on FPGA* design. 11 pipeline stages with registers between rounds, and a sequential key scheduler that loads or reloads a key.
- Interface: `key_load / key_ready`, `start / ready / busy`, `valid / done`, 128-bit `plaintext` and `ciphertext`.
- One block per transaction. The SHA digest is encrypted as two blocks with the key kept loaded.
- Pipelined rather than folded, so its LUT use must be checked against the 40 % limit.

### Integration (`Integration/`)
- Supervisory FSM that streams blocks into SHA-256, captures the digest, then runs two AES blocks and assembles the 256-bit result.
- AXI4-Lite register file (key, block, status, result) and an interrupt output.
- System testbench and bare-metal driver. Full register map and programming sequence are in [`Integration/README.md`](Integration/README.md).

## Data format

- All byte order is big-endian. The SHA digest is `{H0 … H7}`, the same order as the standard hex string.
- AES block 1 is `digest[255:128]` and block 2 is `digest[127:0]`.
- Result = `{ciphertext_block1, ciphertext_block2}`.
- Reset: both cores use a synchronous or asynchronous **active-high** reset. The top level inverts the Zynq `aresetn` once.

## Verification status

| Level | Status |
|---|---|
| SHA-256 unit and system tests (Icarus / xsim) | Pass, 15/15 vectors |
| AES-128 known-answer tests | Provided by the AES testbench (`aes128_tb.v`) |
| Integrated SHA-256 → AES-128 through AXI4-Lite (Vivado 2019.1 xsim) | **Pass.** `AES-128-ECB(00..0f, SHA-256("abc")) = b92b29e0ac1832e951be04d75c5aee67c2d85083607de3e7cc68d1adeea0569c` |

## Running the integrated simulation

1. Create a Vivado project (the repo uses `xc7z020clg400-3`, to be confirmed against the board).
2. Design sources: `Integration/RTL/*.v`, `RTL/*.v`, `aes128_top.v`, `aes_*.v`. Do not add `aes128_tb.v` or `Integration/Testbench/mocks.v`.
3. Simulation source: `Integration/Testbench/crypto_system_tb.v`. Set it as top, set the runtime to `-all`, and run behavioural simulation. Expected output ends with `PASS`.

With Icarus Verilog in Git Bash, from the repo root: `./Integration/run_sim.sh` (real cores) or `./Integration/run_sim.sh mock`.

## Resource summary

Filled in from the Vivado synthesis report for `crypto_top` (100 MHz, out-of-context):

| Resource | Used | Available | % |
|---|---|---|---|
| Slice LUTs | 11 365 | 53 200 | 21.4 % (limit 40 %) |
| Slice registers | 6 192 | 106 400 | 5.8 % |
| Block RAM | _TBD_ | 140 | _TBD_ |
| DSP | _TBD_ | 220 | _TBD_ |
| WNS @ 100 MHz | +2.551 ns | | |

## Open items

- Confirm the exact FPGA part and speed grade of the ALINX XZ7C020 board and re-run synthesis on it.
- Decide the PS-DDR interface: AXI DMA plus AXI4-Stream, or an AXI4 master inside the IP. The current design uses AXI4-Lite registers.
- Confirm whether the output must be the 256-bit `{ct1, ct2}` or a single 128-bit ciphertext.
- Confirm with the instructor that a pipelined (not folded) AES is acceptable; the full design uses 21.4 % of LUTs, within the 40 % limit.

## Credits

- AES-128 pipeline adapted from [bhandgogi/Pipelined-AES-encryption-on-FPGA](https://github.com/bhandgogi/Pipelined-AES-encryption-on-FPGA).
- Reference design: [comododragon/SHA256AES128_FPGA](https://github.com/comododragon/SHA256AES128_FPGA). Alternative references: [plmwd/sha256-accelerator](https://github.com/plmwd/sha256-accelerator), secworks SHA-256.