`timescale 1ns / 1ps

module tb_uart_tx;

    localparam integer CLK_FREQ      = 50_000_000;
    localparam integer BAUD_RATE     = 115_200;
    localparam integer OVERSAMPLE    = 16;
    localparam integer BIT_PERIOD_NS = 16 * 27 * 20; // 8640 ns

    reg        clk;
    reg        rst;
    wire       tick_16x;
    reg  [7:0] tx_data;
    reg        tx_start;
    wire       tx_out;
    wire       tx_busy;

    baud_gen #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE)
    ) u_baud_gen (
        .clk     (clk),
        .rst     (rst),
        .tick_16x(tick_16x)
    );

    uart_tx dut (
        .clk     (clk),
        .rst     (rst),
        .tick_16x(tick_16x),
        .tx_data (tx_data),
        .tx_start(tx_start),
        .tx_out  (tx_out),
        .tx_busy (tx_busy)
    );

    // 50 MHz clock -> 20 ns period
    initial clk = 1'b0;
    always #10 clk = ~clk;

    // Wait for N tick_16x strobes on posedge clk
    task wait_ticks;
        input integer n;
        integer count;
        begin
            count = 0;
            while (count < n) begin
                @(posedge clk);
                #1;
                if (tick_16x === 1'b1) begin
                    count = count + 1;
                end
            end
        end
    endtask

    // Launch one byte and verify the full 8N1 serial frame
    task send_and_check;
        input [7:0] exp_byte;
        input       perturb_mid_frame;
        reg   [7:0] rx_byte;
        integer     bit_i;
        integer     timeout;
        begin
            if (tx_busy !== 1'b0) begin
                $fatal(1, "FAIL: tx_busy high before launch of 0x%02h at t=%0t", exp_byte, $time);
            end

            // Drive tx_start for 1 clock cycle
            @(negedge clk);
            tx_data = exp_byte;
            tx_start = 1'b1;

            @(posedge clk);
            #1;
            if (tx_busy !== 1'b1 || tx_out !== 1'b0) begin
                $fatal(1, "FAIL: expected tx_busy=1 & start bit=0 for 0x%02h at t=%0t", exp_byte, $time);
            end

            @(negedge clk);
            tx_start = 1'b0;
            if (perturb_mid_frame) begin
                // Immediately overwrite tx_data to confirm internal latching
                tx_data = ~exp_byte;
            end

            // Sample start bit at midpoint (8 ticks)
            wait_ticks(8);
            if (tx_out !== 1'b0 || tx_busy !== 1'b1) begin
                $fatal(1, "FAIL: start bit corrupted for 0x%02h at t=%0t", exp_byte, $time);
            end

            // Sample 8 data bits LSB-first at 16-tick intervals
            rx_byte = 8'h00;
            for (bit_i = 0; bit_i < 8; bit_i = bit_i + 1) begin
                wait_ticks(16);
                rx_byte[bit_i] = tx_out;
                if (tx_busy !== 1'b1) begin
                    $fatal(1, "FAIL: tx_busy dropped early on bit %0d of 0x%02h", bit_i, exp_byte);
                end

                // Mid-frame spurious tx_start pulse must be ignored
                if (perturb_mid_frame && bit_i == 3) begin
                    @(negedge clk);
                    tx_start = 1'b1;
                    @(posedge clk);
                    @(negedge clk);
                    tx_start = 1'b0;
                end
            end

            // Sample stop bit at midpoint
            wait_ticks(16);
            if (tx_out !== 1'b1) begin
                $fatal(1, "FAIL: stop bit low for 0x%02h at t=%0t", exp_byte, $time);
            end

            if (rx_byte !== exp_byte) begin
                $fatal(1, "FAIL: decoded 0x%02h, expected 0x%02h at t=%0t", rx_byte, exp_byte, $time);
            end

            // Wait for tx_busy to deassert at end of stop bit
            timeout = 0;
            while (tx_busy === 1'b1) begin
                @(posedge clk);
                #1;
                timeout = timeout + 1;
                if (timeout > 20 * 27) begin
                    $fatal(1, "FAIL: timeout waiting for tx_busy=0 after 0x%02h", exp_byte);
                end
            end

            if (tx_out !== 1'b1) begin
                $fatal(1, "FAIL: tx_out not idle high after 0x%02h", exp_byte);
            end
        end
    endtask

    time t_bit0_start;
    time t_bit0_end;
    time measured_bit_ns;

    initial begin
        $dumpfile("tb_uart_tx.vcd");
        $dumpvars(0, tb_uart_tx);

        rst      = 1'b1;
        tx_data  = 8'h00;
        tx_start = 1'b0;

        // 1. Verify reset state
        repeat (4) begin
            @(posedge clk);
            #1;
            if (tx_out !== 1'b1 || tx_busy !== 1'b0) begin
                $fatal(1, "FAIL: invalid reset state (tx_out=%b, tx_busy=%b)", tx_out, tx_busy);
            end
        end

        @(negedge clk);
        rst = 1'b0;

        // 2. Corner-case byte sweep
        send_and_check(8'h00, 1'b0);
        send_and_check(8'hFF, 1'b0);
        send_and_check(8'h55, 1'b0);
        send_and_check(8'hAA, 1'b0);
        send_and_check(8'h3C, 1'b0);

        // 3. Latch protection + spurious mid-frame tx_start rejection
        send_and_check(8'h5A, 1'b1);

        // 4. Back-to-back transmission (zero idle cycles between frames)
        send_and_check(8'hA5, 1'b0);
        send_and_check(8'hC3, 1'b0);

        // 5. Measure exact bit period on 0x55 (start=0 -> bit0=1 -> bit1=0)
        @(negedge clk);
        tx_data  = 8'h55;
        tx_start = 1'b1;
        @(posedge clk);
        @(negedge clk);
        tx_start = 1'b0;

        @(posedge tx_out);
        t_bit0_start = $time;
        @(negedge tx_out);
        t_bit0_end = $time;

        measured_bit_ns = t_bit0_end - t_bit0_start;
        if (measured_bit_ns !== BIT_PERIOD_NS) begin
            $fatal(1, "FAIL: bit period=%0t ns, expected %0d ns", measured_bit_ns, BIT_PERIOD_NS);
        end

        // Let final frame finish cleanly
        while (tx_busy === 1'b1) begin
            @(posedge clk);
            #1;
        end

        $display("PASS: tb_uart_tx verified 8 bytes, mid-frame protection, back-to-back TX, and exact %0d ns bit period.",
                 measured_bit_ns);
        $finish;
    end

endmodule
