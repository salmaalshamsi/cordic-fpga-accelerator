# AXI4-Lite register map

Base address: `0x44A00000` in the original MicroBlaze system. All registers are 32 bits.

| Offset | Register | Access / purpose |
| --- | --- | --- |
| 0x00 | CONTROL | Write bit 0 = START |
| 0x04 | STATUS | Read bit 0 = BUSY, bit 1 = sticky DONE |
| 0x08 | X_INPUT | Input X, signed Q4.28 |
| 0x0C | Y_INPUT | Input Y, signed Q4.28 |
| 0x10 | ANGLE_INPUT | Input angle in radians, signed Q4.28 |
| 0x14 | X_OUTPUT | Read rotated X |
| 0x18 | Y_OUTPUT | Read rotated Y |
| 0x1C | ANGLE_OUTPUT | Read residual angle |
| 0x20 | CYCLE_COUNT | Read operation cycle count |

Software waits for idle, writes the inputs, issues START, polls DONE, then reads the outputs and cycle count.
