`timescale 1ns / 1ps

module tb_uart_rx;

    localparam integer CLK_FREQ         = 50_000_000;
    localparam integer BAUD_RATE        = 115_200;
    localparam integer OVERSAMPLE       = 16;
    localparam integer NOMINAL_BIT_NS   = 16 * 27 * 20; // 8640 ns
    localparam integer FAST_3PCT_BIT_NS = 8381;         // -3% bit period
    localparam integer SLOW_3PCT_BIT_NS = 8899;         // +3% bit period

    reg  clk;
    reg  rst;
    wire tick_16x;
    reg  rx_in;
    wire [7:0] rx_data;
    wire rx_valid;
    wire rx_framing_err;

    baud_gen #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE)
    ) u_baud_gen (
        .clk (clk),
        .rst (rst),
        .tick_16x(tick_16x)
    );

    uart_rx dut (
        .clk      (clk),
        .rst      (rst),
        .tick_16x (tick_16x),
        .rx_in    (rx_in),
        .rx_data  (rx_data),
        .rx_valid (rx_valid),
        .rx_framing_err(rx_framing_err)
    );

    // 50 MHz clock -> 20 ns period
    initial clk = 1'b0;
    always #10 clk = ~clk;

    // Continuous cycle-by-cycle strobe protocol monitor
    integer   valid_cnt;
    integer   err_cnt;
    reg [7:0] captured_data;
    reg       prev_valid;
    reg       prev_err;

    always @(posedge clk) begin
        if (rst) begin
            valid_cnt  <= 0;
            err_cnt    <= 0;
            captured_data <= 8'h00;
            prev_valid <= 1'b0;
            prev_err   <= 1'b0;
        end else begin
            if (rx_valid && rx_framing_err) begin
                $fatal(1, "FAIL: rx_valid and rx_framing_err asserted together at t=%0t", $time);
            end
            if (rx_valid && prev_valid) begin
                $fatal(1, "FAIL: rx_valid stayed high for >1 cycle at t=%0t", $time);
            end
            if (rx_framing_err && prev_err) begin
                $fatal(1, "FAIL: rx_framing_err stayed high for >1 cycle at t=%0t", $time);
            end
            if (rx_valid) begin
                valid_cnt     <= valid_cnt + 1;
                captured_data <= rx_data;
            end
            if (rx_framing_err) begin
                err_cnt <= err_cnt + 1;
            end
            prev_valid <= rx_valid;
            prev_err   <= rx_framing_err;
        end
    end

    // Drive one valid 8N1 frame at a specified bit period and verify reception
    task send_valid_frame;
        input [7:0]   tx_byte;
        input integer bit_ns;
        integer       i;
        integer       exp_valid_cnt;
        integer       exp_err_cnt;
        begin
            exp_valid_cnt = valid_cnt + 1;
            exp_err_cnt   = err_cnt;

            // Start bit
            rx_in = 1'b0;
            #(bit_ns);

            // 8 data bits, LSB first
            for (i = 0; i < 8; i = i + 1) begin
                rx_in = tx_byte[i];
                #(bit_ns);
            end

            // Stop bit
            rx_in = 1'b1;
            #(bit_ns);

            if (valid_cnt !== exp_valid_cnt) begin
                $fatal(1, "FAIL: expected valid_cnt=%0d after 0x%02h (bit=%0d ns), got %0d",
                       exp_valid_cnt, tx_byte, bit_ns, valid_cnt);
            end
            if (err_cnt !== exp_err_cnt) begin
                $fatal(1, "FAIL: unexpected framing error on valid byte 0x%02h (bit=%0d ns)",
                       tx_byte, bit_ns);
            end
            if (captured_data !== tx_byte) begin
                $fatal(1, "FAIL: received 0x%02h, expected 0x%02h (bit=%0d ns)",
                       captured_data, tx_byte, bit_ns);
            end
        end
    endtask

    // Inject a start-bit glitch shorter than the 8-tick (4320 ns) midpoint
    task send_glitch;
        input integer glitch_ns;
        integer       exp_valid_cnt;
        integer       exp_err_cnt;
        begin
            exp_valid_cnt = valid_cnt;
            exp_err_cnt   = err_cnt;

            rx_in = 1'b0;
            #(glitch_ns);
            rx_in = 1'b1;

            // Wait two full bit periods to ensure FSM returned cleanly to IDLE
            #(2 * NOMINAL_BIT_NS);

            if (valid_cnt !== exp_valid_cnt || err_cnt !== exp_err_cnt) begin
                $fatal(1, "FAIL: %0d ns glitch triggered output (valid=%0d, err=%0d)",
                       glitch_ns, valid_cnt, err_cnt);
            end
        end
    endtask

    // Drive a frame with a corrupted (low) stop bit and verify framing error
    task send_framing_error_frame;
        input [7:0] tx_byte;
        integer     i;
        integer     exp_valid_cnt;
        integer     exp_err_cnt;
        reg   [7:0] prev_rx_data;
        begin
            exp_valid_cnt = valid_cnt;
            exp_err_cnt   = err_cnt + 1;
            prev_rx_data  = rx_data;

            // Start bit
            rx_in = 1'b0;
            #(NOMINAL_BIT_NS);

            // 8 data bits, LSB first
            for (i = 0; i < 8; i = i + 1) begin
                rx_in = tx_byte[i];
                #(NOMINAL_BIT_NS);
            end

            // Bad stop bit (0) held past midpoint (6000 ns), then line returns idle high
            rx_in = 1'b0;
            #(6000);
            rx_in = 1'b1;

            // Wait for any post-error line release to settle cleanly in IDLE
            #(2 * NOMINAL_BIT_NS);

            if (err_cnt !== exp_err_cnt) begin
                $fatal(1, "FAIL: expected err_cnt=%0d on bad stop bit, got %0d",
                       exp_err_cnt, err_cnt);
            end
            if (valid_cnt !== exp_valid_cnt) begin
                $fatal(1, "FAIL: rx_valid pulsed on framing error frame");
            end
            if (rx_data !== prev_rx_data) begin
                $fatal(1, "FAIL: rx_data overwritten on framing error (was 0x%02h, now 0x%02h)",
                       prev_rx_data, rx_data);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_uart_rx.vcd");
        $dumpvars(0, tb_uart_rx);

        rst = 1'b1;
        rx_in = 1'b1;

        // 1. Verify reset state
        repeat (4) begin
            @(posedge clk);
            #1;
            if (rx_valid !== 1'b0 || rx_framing_err !== 1'b0 || rx_data !== 8'h00) begin
                $fatal(1, "FAIL: invalid reset state (valid=%b, err=%b, data=0x%02h)",
                       rx_valid, rx_framing_err, rx_data);
            end
        end

        @(negedge clk);
        rst = 1'b0;
        #(2 * NOMINAL_BIT_NS);

        // 2. Corner-case nominal byte sweep
        send_valid_frame(8'h00, NOMINAL_BIT_NS);
        send_valid_frame(8'hFF, NOMINAL_BIT_NS);
        send_valid_frame(8'h55, NOMINAL_BIT_NS);
        send_valid_frame(8'hAA, NOMINAL_BIT_NS);
        send_valid_frame(8'h3C, NOMINAL_BIT_NS);
        send_valid_frame(8'hA5, NOMINAL_BIT_NS);

        // 3. Back-to-back frames with zero idle gap
        send_valid_frame(8'h12, NOMINAL_BIT_NS);
        send_valid_frame(8'h34, NOMINAL_BIT_NS);

        // 4. Start-bit glitch rejection + recovery
        #(NOMINAL_BIT_NS);
        send_glitch(60);
        send_glitch(2000);
        send_valid_frame(8'h5A, NOMINAL_BIT_NS);

        // 5. Framing-error injection + recovery
        #(NOMINAL_BIT_NS);
        send_framing_error_frame(8'hE7);
        send_valid_frame(8'hC3, NOMINAL_BIT_NS);

        // 6. +/-3% baud-rate drift stress test
        #(NOMINAL_BIT_NS);
        send_valid_frame(8'h69, FAST_3PCT_BIT_NS);
        #(NOMINAL_BIT_NS);
        send_valid_frame(8'h96, SLOW_3PCT_BIT_NS);

        #(NOMINAL_BIT_NS);
        $display("PASS: tb_uart_rx verified %0d valid bytes (incl. back-to-back & +/-3%% drift), 2 glitches rejected, and %0d framing error.",
                 valid_cnt, err_cnt);
        $finish;
    end

endmodule
