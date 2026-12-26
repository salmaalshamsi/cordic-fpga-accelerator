# Memory-Mapped CORDIC Accelerator on FPGA

A collaborative project developed by a team of three female students for COE 302 — Design and Modeling of Digital Systems at KFUPM (Fall 2026). It implements fixed-point vector rotation using a hardware CORDIC engine on a Nexys A7-100T FPGA, exposed to a MicroBlaze processor through AXI4-Lite.

## System architecture

```mermaid
flowchart LR
    A[MicroBlaze C application] --> B[AXI4-Lite registers]
    B --> C[CORDIC controller and datapath]
    C --> B
    B --> A
    A --> D[UART console]
```

- Signed 32-bit Q4.28 arithmetic; rotation range from −π to +π using range reduction.
- 20 iterative micro-rotations and shift-add gain correction; no DSP multiplier in the CORDIC IP.
- A memory-mapped AXI4-Lite interface with START, BUSY, DONE and output registers.
- A bare-metal C application with a bit-exact software reference and interactive UART testing.

## Verification and implementation results

| Metric | Recorded result |
| --- | --- |
| Directed AXI simulation | 3/3 passed |
| Random AXI simulation | 100/100 passed (seed 302) |
| Hardware tests | 12/12 passed, bit-exact against C reference |
| Functional cross coverage | 16/16 defined angle × input-sign bins |
| Maximum sampled absolute X/Y error | 1.99 × 10⁻⁶ |
| Maximum sampled residual angle | 1.90 × 10⁻⁶ rad |
| Core latency | 22 cycles (~244.4 ns at 90 MHz) |
| Achieved internal clock | 90 MHz |
| Post-route setup WNS / TNS | +0.057 ns / 0.000 ns |
| Failing setup endpoints | 0 |

The original 100 MHz timing target was not met. The team achieved timing closure at 90 MHz. The numerical errors are maxima of the sampled random vectors; functional coverage is for the defined bins, not RTL code coverage. Results are from the original team report and final Vivado reports, not a new hardware run.

### Simulation evidence

![Random test result from original Vivado simulation](docs/evidence/random-test-results.png)

[Functional coverage and error measurements](docs/evidence/functional-coverage.png) · [AXI transaction waveform](docs/evidence/axi-transactions.png) · [Handshake and result waveform](docs/evidence/handshake-and-results.png)

## Repository layout

| Directory | Contents |
| --- | --- |
| `rtl/` | CORDIC core and AXI wrapper RTL |
| `simulation/` | Directed and random self-checking team testbenches |
| `software/` | MicroBlaze C application and reference model |
| `constraints/` | Nexys A7 pin and external clock constraints |
| `vivado/` | Original block-design and HDL wrapper snapshots |
| `reports/` | Final timing, utilization and bus-skew reports |
| `docs/` | Register map, evidence and reproduction notes |

## Tools and reproduction

Vivado / Vitis 2026.1, Verilog, C, AXI4-Lite, MicroBlaze, Nexys A7-100T (`xc7a100tcsg324-1`). See [Reproduction notes](docs/reproduction.md) and the [register map](docs/register-map.md).

This is a source-focused academic portfolio edition, not a complete exported Vivado/Vitis workspace. Vendor-generated IP, BSPs, build products, caches and the original course report are intentionally omitted. Historical results are documented above.

## Attribution

Developed collaboratively by three female students as part of COE 302 — Design and Modeling of Digital Systems at KFUPM. Shared with the team’s permission. No open-source license is granted by this repository. Original vendor notices remain where applicable.
