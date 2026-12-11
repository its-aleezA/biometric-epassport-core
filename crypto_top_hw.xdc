# =============================================================================
# crypto_top_hw.xdc  --  xc7z020clg400 (Zynq-7020)
# Use with crypto_top packaged as an IP and driven by the Zynq PS (block design).
# =============================================================================

# ---- Clock -------------------------------------------------------------------
# In a block design, aclk comes from the PS (FCLK_CLK0). Vivado creates that clock
# automatically from the PS7 settings, so NO create_clock is needed there.
# Set the FCLK_CLK0 frequency in the PS7 configuration (100 MHz matches the
# timing runs: WNS +2.551 ns at 10 ns).
#
# Uncomment ONLY for stand-alone (non block-design) synthesis of crypto_top:
# create_clock -period 10.000 -name aclk [get_ports aclk]

# ---- Optional: interrupt output on a PL LED -----------------------------------
# AXI4-Lite, aclk and aresetn connect to the PS inside the block design, so they
# need NO pin constraints. Only signals that leave the chip need pins.
# 'irq' can go to the PS (IRQ_F2P) with no pin, or to an LED:
#
# Fill <PIN> from your ALINX XZ7C020 schematic / user manual (not guessed here):
#set_property PACKAGE_PIN <PIN>     [get_ports irq_led]
#set_property IOSTANDARD  LVCMOS33  [get_ports irq_led]
