#!/usr/bin/env bash
# Run from the REPO ROOT in Git Bash. Usage: ./Integration/run_sim.sh [mock]
set -e
OUT=/tmp/integ_sim
if [ "$1" = "mock" ]; then
  iverilog -g2005 -DMOCK_CORES -o $OUT Integration/Testbench/crypto_system_tb.v Integration/RTL/*.v Integration/Testbench/mocks.v
else
  iverilog -g2005 -o $OUT Integration/Testbench/crypto_system_tb.v Integration/RTL/*.v RTL/*.v \
      aes128_top.v aes_addroundkey.v aes_key_expand.v aes_mixcolumns.v aes_sbox.v aes_shiftrows.v aes_subbytes.v
fi
vvp $OUT
