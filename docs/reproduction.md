# Reproduction notes

## RTL simulation

In Vivado 2026.1, create an RTL simulation project and add the three Verilog design sources in `rtl/`. Add `simulation/tb_cordic_axi.v` and `simulation/tb_cordic_random.v` as simulation sources. Set one testbench as the simulation top, launch behavioral simulation and run to completion. Repeat for the other top. The original testbenches use a ~90 MHz clock (5.556 ns half-period) and compare raw Q4.28 outputs and a 22-cycle operation against the recorded reference vectors. The directed testbench should report 3/3 passes and the random testbench 100/100 passes when the original design and environment reproduce the reported results.

The two testbench files were recovered from Appendix D of the team report; page numbers and PDF line-wrap artifacts were removed. All 103 sets of expected values were checked against the original C reference compiled on the host during portfolio preparation. This does not revalidate the AXI handshakes or RTL simulator results. A new xsim run was not performed in the portfolio preparation environment.

## FPGA integration

The original board uses a 100 MHz external input and a Clocking Wizard configured for a 90 MHz internal clock. The `vivado/` block-design snapshot is supplied as a reference for reconstructing the system, not as a ready-to-open full project. Recreate the packaged `cordic_axi` custom IP with the original RTL, then recreate or import the block design with matching IP versions in Vivado 2026.1. Apply the board constraints and regenerate the wrapper and vendor IP outputs. Validate timing and regenerate an XSA for Vitis. Build the C application for the MicroBlaze standalone domain using its generated BSP and platform source files. Run on the board and use the UART console for automatic/manual testing.

The full original design was implemented on Nexys A7-100T; the source-focused export has not been rebuilt or tested on hardware. Keep the original project archive privately for full restoration.

## Portfolio preparation

The implementation RTL and C application are preserved; the core header had student identifiers removed, and report headers had local host/file paths removed. The screenshots are unchanged extracts from the team report. The README and reproduction documentation were prepared for the portfolio, with no change to the implementation logic. The original report and generated compiler/IP/cache/bitstream files are not included.
