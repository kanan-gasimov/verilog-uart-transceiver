# Parameterized UART 8N1 Transceiver (Verilog)

Synthesizable 8N1 UART TX/RX core with configurable `CLK_FREQ` and `BAUD_RATE`, 16x oversampling, 2-FF RX synchronizer, start-bit glitch rejection, and framing-error detection.

**Status:** Work in progress — Day 1 specification and architecture complete.

- Hardware specification: [`docs/spec.md`](docs/spec.md)
- Block diagram: [`docs/img/block_diagram.png`](docs/img/block_diagram.png)
- RX FSM: [`docs/img/fsm_rx.png`](docs/img/fsm_rx.png)
