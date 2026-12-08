`timescale 1ns / 1ps

module uart_top #(
    parameter integer CLK_FREQ = 50_000_000,
    parameter integer BAUD_RATE = 115_200,
    parameter integer OVERSAMPLE = 16
) (
    input  wire clk,
    input  wire rst,
    input  wire [7:0] tx_data,
    input  wire tx_start,
    output wire tx_out,
    output wire tx_busy,
    input  wire rx_in,
    output wire [7:0] rx_data,
    output wire rx_valid,
    output wire rx_framing_err
);

    wire tick_16x;

    baud_gen #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE)
    ) u_baud_gen (
        .clk     (clk),
        .rst     (rst),
        .tick_16x(tick_16x)
    );

    uart_tx u_uart_tx (
        .clk     (clk),
        .rst     (rst),
        .tick_16x(tick_16x),
        .tx_data (tx_data),
        .tx_start(tx_start),
        .tx_out  (tx_out),
        .tx_busy (tx_busy)
    );

    uart_rx u_uart_rx (
        .clk           (clk),
        .rst           (rst),
        .tick_16x      (tick_16x),
        .rx_in         (rx_in),
        .rx_data       (rx_data),
        .rx_valid      (rx_valid),
        .rx_framing_err(rx_framing_err)
    );

endmodule
