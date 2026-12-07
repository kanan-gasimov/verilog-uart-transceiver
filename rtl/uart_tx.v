`timescale 1ns / 1ps

module uart_tx (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick_16x,
    input  wire [7:0] tx_data,
    input  wire       tx_start,
    output reg        tx_out,
    output reg        tx_busy
);

    localparam [1:0] STATE_IDLE  = 2'd0;
    localparam [1:0] STATE_START = 2'd1;
    localparam [1:0] STATE_DATA  = 2'd2;
    localparam [1:0] STATE_STOP  = 2'd3;

    reg [1:0] state;
    reg [3:0] tick_cnt;
    reg [2:0] bit_idx;
    reg [7:0] shift_reg;

    always @(posedge clk) begin
        if (rst) begin
            state     <= STATE_IDLE;
            tick_cnt  <= 4'd0;
            bit_idx   <= 3'd0;
            shift_reg <= 8'h00;
            tx_out    <= 1'b1;
            tx_busy   <= 1'b0;
        end else begin
            case (state)
                STATE_IDLE: begin
                    tx_out  <= 1'b1;
                    tx_busy <= 1'b0;
                    if (tx_start) begin
                        shift_reg <= tx_data;
                        tick_cnt  <= 4'd0;
                        bit_idx   <= 3'd0;
                        tx_out    <= 1'b0; // Drive start bit immediately
                        tx_busy   <= 1'b1;
                        state     <= STATE_START;
                    end
                end

                STATE_START: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt  <= 4'd0;
                            bit_idx   <= 3'd0;
                            tx_out    <= shift_reg[0]; // Drive LSB (bit 0)
                            shift_reg <= {1'b0, shift_reg[7:1]};
                            state     <= STATE_DATA;
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                STATE_DATA: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt <= 4'd0;
                            if (bit_idx == 3'd7) begin
                                tx_out <= 1'b1; // Drive stop bit
                                state  <= STATE_STOP;
                            end else begin
                                tx_out    <= shift_reg[0];
                                shift_reg <= {1'b0, shift_reg[7:1]};
                                bit_idx   <= bit_idx + 3'd1;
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
                            tx_busy  <= 1'b0;
                            tx_out   <= 1'b1;
                            state    <= STATE_IDLE;
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                default: begin
                    state     <= STATE_IDLE;
                    tick_cnt  <= 4'd0;
                    bit_idx   <= 3'd0;
                    tx_out    <= 1'b1;
                    tx_busy   <= 1'b0;
                end
            endcase
        end
    end

endmodule
