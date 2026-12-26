
## Nexys A7-100T Constraints

## 100 MHz Clock
set_property -dict {PACKAGE_PIN E3 IOSTANDARD LVCMOS33} [get_ports clk_in1_0]
create_clock -period 10.000 [get_ports clk_in1_0]

## CPU Reset - Active Low
set_property -dict {PACKAGE_PIN C12 IOSTANDARD LVCMOS33} [get_ports ext_reset_in_0]

## USB-UART
set_property -dict {PACKAGE_PIN C4 IOSTANDARD LVCMOS33} [get_ports UART_0_rxd]
set_property -dict {PACKAGE_PIN D4 IOSTANDARD LVCMOS33} [get_ports UART_0_txd]
