//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2026 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2026.1 (win64) Build 6511674 Tue Jun 16 11:02:23 MDT 2026
//Date        : Wed Nov 25 18:52:53 2026
//Host        : [redacted for privacy]
//Command     : generate_target design_1_wrapper.bd
//Design      : design_1_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module design_1_wrapper
   (UART_0_rxd,
    UART_0_txd,
    clk_in1_0,
    ext_reset_in_0);
  input UART_0_rxd;
  output UART_0_txd;
  input clk_in1_0;
  input ext_reset_in_0;

  wire UART_0_rxd;
  wire UART_0_txd;
  wire clk_in1_0;
  wire ext_reset_in_0;

  design_1 design_1_i
       (.UART_0_rxd(UART_0_rxd),
        .UART_0_txd(UART_0_txd),
        .clk_in1_0(clk_in1_0),
        .ext_reset_in_0(ext_reset_in_0));
endmodule
