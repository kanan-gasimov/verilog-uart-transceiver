# Parameterized UART 8N1 Transceiver — Hardware Specification

## 1. Overview
This document defines the hardware contract for a synthesizable, parameterized **8N1 UART Transceiver** (`uart_top`) written in Verilog-2001. It supports full-duplex serial transmission and reception using a shared 16x oversampling tick generator, 2-flip-flop RX metastability synchronization, start-bit glitch rejection, and stop-bit framing-error detection.

## 2. Parameters & Baud-Rate Math

| Parameter | Default | Description |
| :--- | :--- | :--- |
| `CLK_FREQ` | `50_000_000` | System clock frequency in Hz (50 MHz) |
| `BAUD_RATE` | `115_200` | Target serial baud rate in bps |
| `OVERSAMPLE` | `16` | Oversampling factor per bit period (fixed at 16 for v1) |

### Divider Calculation
To generate the 16x oversampling strobe (`tick_16x`), the baud divider is rounded to the nearest integer:

- **Ideal divider:** `50,000,000 / (115,200 * 16) = 27.1267`
- **Implemented divider (`DIVISOR`):** `27` (counter counts `0` to `26`, pulsing `tick_16x` for 1 clock cycle on wrap)
- **Actual baud rate:** `50,000,000 / (27 * 16) = 115,740.74 bps`
- **Baud-rate error:** `+0.47%` (well within standard 8N1 UART tolerance of roughly ±2% per side)

## 3. Frame Format & Conventions
- **Frame:** 8N1 — 1 Start bit (`0`), 8 Data bits (**LSB first**, `bit[0]` to `bit[7]`), No Parity, 1 Stop bit (`1`).
- **Idle State:** Serial lines (`tx_out`, `rx_in`) idle HIGH (`1'b1`).
- **Reset Convention:** Active-high **synchronous** reset (`rst`). All state registers and outputs reset on `posedge clk` when `rst == 1'b1`.

## 4. Top-Level Port Interface (`uart_top`)

| Port | Direction | Width | Reset Value | Behavior / Handshake |
| :--- | :--- | :--- | :--- | :--- |
| `clk` | input | 1 | — | System clock (`CLK_FREQ`) |
| `rst` | input | 1 | — | Active-high synchronous reset |
| `tx_data` | input | 8 | — | Parallel byte to transmit (latched when `tx_start` is accepted) |
| `tx_start` | input | 1 | — | 1-cycle strobe to start TX; ignored while `tx_busy == 1'b1` |
| `tx_busy` | output | 1 | `1'b0` | HIGH from start-bit launch through end of stop bit |
| `tx_out` | output | 1 | `1'b1` | Serial TX line (idles HIGH) |
| `rx_in` | input | 1 | — | Asynchronous serial RX line (idles HIGH) |
| `rx_data` | output | 8 | `8'h00` | Latched received byte; valid when `rx_valid` pulses |
| `rx_valid` | output | 1 | `1'b0` | 1-cycle strobe when a frame finishes with a valid HIGH stop bit |
| `rx_framing_err` | output | 1 | `1'b0` | 1-cycle strobe if the sampled stop bit is LOW (`rx_valid` stays `0`) |

## 5. Internal Architecture & Submodules

### 5.1 `baud_gen`
- **Inputs:** `clk`, `rst`
- **Outputs:** `tick_16x` (1-cycle strobe at `16 * BAUD_RATE`)
- **Behavior:** Free-running modulo-`DIVISOR` counter. Avoids clock-gating or derived clocks; all flip-flops remain on the single `clk` domain.

### 5.2 `uart_tx`
- **Inputs:** `clk`, `rst`, `tick_16x`, `tx_data[7:0]`, `tx_start`
- **Outputs:** `tx_out`, `tx_busy`
- **FSM States:** `IDLE` -> `START` -> `DATA` -> `STOP` -> `IDLE`
- **Behavior:**
  - In `IDLE`, when `tx_start == 1'b1`, latches `tx_data` into an internal shift register, asserts `tx_busy = 1'b1`, drives `tx_out = 1'b0`, clears `tick_cnt = 0`, and enters `START`.
  - Counts 16 `tick_16x` strobes per bit across `START` (1 bit), `DATA` (8 bits, LSB first), and `STOP` (`tx_out = 1'b1`, 1 bit).
  - Launch latency is less than 1/16th of a bit period.

### 5.3 `uart_rx`
- **Inputs:** `clk`, `rst`, `tick_16x`, `rx_in`
- **Outputs:** `rx_data[7:0]`, `rx_valid`, `rx_framing_err`
- **Synchronizer:** Two-stage flip-flop synchronizer (`rx_sync1` -> `rx_sync2`, both reset to `1'b1`) isolates asynchronous `rx_in` from the RX FSM to mitigate metastability.
- **FSM States:** `IDLE` -> `START` -> `DATA` -> `STOP` -> `IDLE`
- **Behavior:**
  - **`IDLE`:** Monitors `rx_sync2`. On `rx_sync2 == 1'b0`, clears `tick_cnt = 0` and enters `START`.
  - **`START` (Glitch Rejection):** Counts `tick_16x` strobes until `tick_cnt == 7` (mid-bit). If `rx_sync2 == 1'b0`, clears `tick_cnt = 0` and `bit_idx = 0`, and enters `DATA`. If `rx_sync2 == 1'b1`, treats the pulse as noise and returns to `IDLE`.
  - **`DATA`:** Samples `rx_sync2` at every `tick_cnt == 15` (center of each data bit) and shifts into `rx_shift` LSB-first. After `bit_idx == 7`, transitions to `STOP`.
  - **`STOP`:** Waits until `tick_cnt == 15` (center of stop bit). If `rx_sync2 == 1'b1`, latches `rx_data <= rx_shift` and pulses `rx_valid` for 1 clock cycle. If `rx_sync2 == 1'b0`, pulses `rx_framing_err` for 1 clock cycle and does not assert `rx_valid`.

## 6. Verification Plan
1. **Unit — `tb_baud_gen`:** Verify exact `tick_16x` pulse width (1 `clk` cycle) and period (`DIVISOR` clocks).
2. **Unit — `tb_uart_tx`:** Self-checking serial bit sampler verifying `0x00`, `0xFF`, `0x55`, `0xAA`, exact bit durations, `tx_busy` timing, and back-to-back transfers.
3. **System — `tb_uart_top` (Loopback):** 100+ randomized bytes transmitted through `tx_out -> rx_in` with automated `$fatal` checks on byte mismatch or timeout.
4. **Fault Injection:** Mid-frame synchronous reset, false start-bit glitch (shorter than half a bit period), forced LOW stop bit (`rx_framing_err` check), and ±2% baud-rate clock drift.
5. **Static Lint:** Clean pass with `verilator --lint-only -Wall`.

## 7. Explicit v1 Non-Goals
- Configurable parity bit (even/odd)
- Configurable stop-bit width (1.5 or 2 stop bits)
- Internal TX/RX FIFO buffers
- Hardware flow control (RTS/CTS)
