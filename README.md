# Parameterized UART 8N1 Transceiver (Verilog)

[![CI](https://github.com/kanan-gasimov/verilog-uart-transceiver/actions/workflows/ci.yml/badge.svg)](https://github.com/kanan-gasimov/verilog-uart-transceiver/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A synthesizable, parameterized **8N1 UART TX/RX core** written in IEEE 1364-2001 Verilog. Designed around a single synchronous clock domain with a 16x oversampling baud tick generator, registered outputs, 2-FF asynchronous input synchronization, start-bit glitch rejection, and framing-error detection.

---

## Key Features & Default Configuration

| Parameter / Feature | Specification |
| :--- | :--- |
| **Frame Format** | 8N1 (1 start bit, 8 data bits LSB-first, no parity, 1 stop bit) |
| **Default Clock (`CLK_FREQ`)** | 50 MHz (parameterized) |
| **Default Baud (`BAUD_RATE`)** | 115,200 bps (parameterized; verified at 115,200 & 57,600 bps) |
| **Oversampling (`OVERSAMPLE`)** | 16x (`DIVISOR = 27`, actual baud = 115,741 bps, **+0.47% error**) |
| **Clocking & Reset** | Single-clock synchronous design, active-high synchronous reset |
| **RX Synchronization** | 2-FF synchronizer resetting to idle-high (`1'b1`) |
| **Noise & Error Handling** | Start-bit midpoint glitch rejection; stop-bit framing-error strobe |
| **Static Verification** | Clean pass under `verilator --lint-only -Wall` (0 warnings) |

---

## Architecture

Full hardware specification and timing contracts are documented in [`docs/spec.md`](docs/spec.md).

### Top-Level Block Diagram
![UART Top-Level Block Diagram](docs/img/block_diagram.png)

### Receiver FSM
![UART RX FSM](docs/img/fsm_rx.png)

---

## Repository Structure

```text
verilog-uart-transceiver/
├── .github/workflows/ci.yml   # Automated Verilator lint + Icarus Verilog regression
├── docs/
│   ├── spec.md                # Hardware specification, port map, timing & error math
│   └── img/                   # Architecture diagrams and Surfer waveform captures
├── rtl/
│   ├── baud_gen.v             # Parameterized 16x oversampling tick generator
│   ├── uart_tx.v              # 8N1 TX FSM with registered outputs & input latching
│   ├── uart_rx.v              # 16x oversampled RX FSM with 2-FF sync & error detection
│   └── uart_top.v             # Full-duplex transceiver top-level wrapper
├── tb/
│   ├── tb_baud_gen.v          # Period accuracy, 1-cycle strobe width, mid-run reset
│   ├── tb_uart_tx.v           # Corner bytes, latch/busy protection, exact 8640 ns bit width
│   ├── tb_uart_rx.v           # Back-to-back, glitch rejection, framing error, +/-3% drift
│   └── tb_uart_top.v          # Full-duplex pair, 57,600-baud test, 256-byte sweep
└── Makefile                   # One-command lint, simulation, and cleanup
```

---

## Verification Summary

All testbenches are fully self-checking (`$fatal` on any mismatch or protocol violation) and run automatically on every push via GitHub Actions.

| Testbench | Scope & Edge Cases Verified | Status |
| :--- | :--- | :--- |
| `tb_baud_gen` | 20 consecutive ticks at exact 27-cycle period, 1-cycle pulse width, mid-count synchronous reset recovery | PASS |
| `tb_uart_tx` | Corner bytes (`0x00`, `0xFF`, `0x55`, `0xAA`, `0x3C`), mid-frame `tx_data` corruption & spurious `tx_start` rejection, back-to-back TX, exact `8640 ns` bit period | PASS |
| `tb_uart_rx` | Nominal & back-to-back frames, `60 ns` & `2000 ns` start-bit glitch rejection, corrupted stop-bit framing error & recovery, ±3% baud-rate drift (`8381 ns` / `8899 ns`) | PASS |
| `tb_uart_top` | Simultaneous full-duplex (`dut_a` ↔ `dut_b`), non-default `BAUD_RATE=57600` loopback, exhaustive 256-byte (`0x00`–`0xFF`) sweep with 0 errors | PASS |

---

## Simulation Waveforms

### Transmitter (`tb_uart_tx`)
*Corner-case bytes (`0xFF`, `0x55`, `0xAA`, `0x3C`) and mid-frame `tx_start` rejection while transmitting latched `0x5A`.*
![TX Waveform](docs/img/wave_tx.png)

### Receiver Glitch Rejection & Error Handling (`tb_uart_rx`)
*2-FF synchronized reception showing `60 ns` and `2000 ns` start-bit glitches rejected (`state` 0 → 1 → 0) followed by clean recovery on `0x5A`.*
![RX Waveform](docs/img/wave_rx.png)

### Full-Duplex Loopback (`tb_uart_top`)
*Simultaneous bidirectional transmission between cross-wired `uart_top` instances at 115,200 baud.*
![Loopback Waveform](docs/img/wave_loopback.png)

---

## Quick Start

**Prerequisites:** `verilator`, `iverilog` (`vvp`), and optionally `surfer` for waveform viewing.

```bash
# Clone the repository
git clone [https://github.com/kanan-gasimov/verilog-uart-transceiver.git](https://github.com/kanan-gasimov/verilog-uart-transceiver.git)
cd verilog-uart-transceiver

# Run Verilator static lint (-Wall) and all 4 self-checking testbenches
make all

# Inspect waveforms (example)
surfer tb_uart_top.vcd

# Remove generated simulation artifacts
make clean
```

## License

Released under the [MIT License](LICENSE).