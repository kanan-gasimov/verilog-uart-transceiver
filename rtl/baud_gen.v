`timescale 1ns / 1ps

module baud_gen #(
    parameter integer CLK_FREQ   = 50_000_000,
    parameter integer BAUD_RATE  = 115_200,
    parameter integer OVERSAMPLE = 16
) (
    input  wire clk,
    input  wire rst,
    output reg  tick_16x
);

    // Rounded integer divider: 50,000,000 / (115,200 * 16) = 27.1267 -> 27
    localparam integer DIVISOR = (CLK_FREQ + ((BAUD_RATE * OVERSAMPLE) / 2)) / (BAUD_RATE * OVERSAMPLE);
    localparam integer CNT_WIDTH = (DIVISOR > 1) ? $clog2(DIVISOR) : 1;
    localparam integer MAX_COUNT_INT = DIVISOR - 1;
    localparam integer ONE_INT = 1;

    localparam [CNT_WIDTH-1:0] MAX_COUNT = MAX_COUNT_INT[CNT_WIDTH-1:0];
    localparam [CNT_WIDTH-1:0] ONE = ONE_INT[CNT_WIDTH-1:0];

    reg [CNT_WIDTH-1:0] cnt;

    always @(posedge clk) begin
        if (rst) begin
            cnt <= {CNT_WIDTH{1'b0}};
            tick_16x <= 1'b0;
        end else if (cnt == MAX_COUNT) begin
            cnt <= {CNT_WIDTH{1'b0}};
            tick_16x <= 1'b1;
        end else begin
            cnt <= cnt + ONE;
            tick_16x <= 1'b0;
        end
    end

endmodule
