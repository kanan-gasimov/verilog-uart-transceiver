`timescale 1ns / 1ps

module uart_rx (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick_16x,
    input  wire       rx_in,
    output reg  [7:0] rx_data,
    output reg        rx_valid,
    output reg        rx_framing_err
);

    localparam [1:0] STATE_IDLE  = 2'd0;
    localparam [1:0] STATE_START = 2'd1;
    localparam [1:0] STATE_DATA  = 2'd2;
    localparam [1:0] STATE_STOP  = 2'd3;

    // 2-FF synchronizer for asynchronous rx_in
    reg rx_sync1;
    reg rx_sync2;

    reg [1:0] state;
    reg [3:0] tick_cnt;
    reg [2:0] bit_idx;
    reg [7:0] shift_reg;

    always @(posedge clk) begin
        if (rst) begin
            rx_sync1  <= 1'b1;
            rx_sync2 <= 1'b1;
            state         <= STATE_IDLE;
            tick_cnt   <= 4'd0;
            bit_idx      <= 3'd0;
            shift_reg <= 8'h00;
            rx_data    <= 8'h00;
            rx_valid    <= 1'b0;
            rx_framing_err <= 1'b0;
        end else begin
            // Synchronize external serial input
            rx_sync1 <= rx_in;
            rx_sync2 <= rx_sync1;

            // Default single-cycle output strobes low
            rx_valid <= 1'b0;
            rx_framing_err <= 1'b0;

            case (state)
                STATE_IDLE: begin
                    tick_cnt <= 4'd0;
                    bit_idx  <= 3'd0;
                    if (rx_sync2 == 1'b0) begin
                        state <= STATE_START;
                    end
                end

                STATE_START: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd7) begin
                            tick_cnt <= 4'd0;
                            if (rx_sync2 == 1'b0) begin
                                bit_idx <= 3'd0;
                                state <= STATE_DATA;
                            end else begin
                                // Start-bit glitch rejected
                                state <= STATE_IDLE;
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                STATE_DATA: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt <= 4'd0;
                            shift_reg <= {rx_sync2, shift_reg[7:1]};
                            if (bit_idx == 3'd7) begin
                                state <= STATE_STOP;
                            end else begin
                                bit_idx <= bit_idx + 3'd1;
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                STATE_STOP: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt <= 4'd0;
                            state <= STATE_IDLE;
                            if (rx_sync2 == 1'b1) begin
                                rx_data <= shift_reg;
                                rx_valid <= 1'b1;
                            end else begin
                                rx_framing_err <= 1'b1;
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                default: begin
                    state        <= STATE_IDLE;
                    tick_cnt  <= 4'd0;
                    bit_idx     <= 3'd0;
                    rx_valid   <= 1'b0;
                    rx_framing_err <= 1'b0;
                end
            endcase
        end
    end

endmodule
