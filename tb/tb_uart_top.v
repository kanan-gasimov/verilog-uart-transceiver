`timescale 1ns / 1ps

module tb_uart_top;

    localparam integer CLK_FREQ   = 50_000_000;
    localparam integer OVERSAMPLE = 16;

    reg clk;
    reg rst;

    // 50 MHz clock -> 20 ns period
    initial clk = 1'b0;
    always #10 clk = ~clk;

    // -------------------------------------------------------------------------
    // Instance A & B: Full-duplex cross-wired pair at 115,200 baud
    // -------------------------------------------------------------------------
    reg [7:0] a_tx_data;
    reg a_tx_start;
    wire a_tx_out;
    wire a_tx_busy;
    wire [7:0] a_rx_data;
    wire a_rx_valid;
    wire a_rx_err;

    reg [7:0] b_tx_data;
    reg b_tx_start;
    wire b_tx_out;
    wire b_tx_busy;
    wire [7:0] b_rx_data;
    wire b_rx_valid;
    wire b_rx_err;

    uart_top #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (115_200),
        .OVERSAMPLE(OVERSAMPLE)
    ) dut_a (
        .clk      (clk),
        .rst      (rst),
        .tx_data  (a_tx_data),
        .tx_start (a_tx_start),
        .tx_out   (a_tx_out),
        .tx_busy  (a_tx_busy),
        .rx_in    (b_tx_out),
        .rx_data  (a_rx_data),
        .rx_valid (a_rx_valid),
        .rx_framing_err(a_rx_err)
    );

    uart_top #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (115_200),
        .OVERSAMPLE(OVERSAMPLE)
    ) dut_b (
        .clk      (clk),
        .rst      (rst),
        .tx_data  (b_tx_data),
        .tx_start (b_tx_start),
        .tx_out   (b_tx_out),
        .tx_busy  (b_tx_busy),
        .rx_in    (a_tx_out),
        .rx_data  (b_rx_data),
        .rx_valid (b_rx_valid),
        .rx_framing_err(b_rx_err)
    );

    // -------------------------------------------------------------------------
    // Instance C: Parameterized loopback check at 57,600 baud
    // -------------------------------------------------------------------------
    reg [7:0] c_tx_data;
    reg c_tx_start;
    wire c_tx_out;
    wire c_tx_busy;
    wire [7:0] c_rx_data;
    wire c_rx_valid;
    wire c_rx_err;

    uart_top #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (57_600),
        .OVERSAMPLE(OVERSAMPLE)
    ) dut_c (
        .clk      (clk),
        .rst      (rst),
        .tx_data  (c_tx_data),
        .tx_start (c_tx_start),
        .tx_out   (c_tx_out),
        .tx_busy  (c_tx_busy),
        .rx_in    (c_tx_out),
        .rx_data  (c_rx_data),
        .rx_valid (c_rx_valid),
        .rx_framing_err(c_rx_err)
    );

    // -------------------------------------------------------------------------
    // Continuous RX monitors for A, B, and C
    // -------------------------------------------------------------------------
    integer   a_rx_cnt, b_rx_cnt, c_rx_cnt;
    reg [7:0] a_last_rx, b_last_rx, c_last_rx;

    always @(posedge clk) begin
        if (rst) begin
            a_rx_cnt <= 0;
            b_rx_cnt <= 0;
            c_rx_cnt <= 0;
            a_last_rx <= 8'h00;
            b_last_rx <= 8'h00;
            c_last_rx <= 8'h00;
        end else begin
            if (a_rx_err) $fatal(1, "FAIL: unexpected framing error on dut_a at t=%0t", $time);
            if (b_rx_err) $fatal(1, "FAIL: unexpected framing error on dut_b at t=%0t", $time);
            if (c_rx_err) $fatal(1, "FAIL: unexpected framing error on dut_c at t=%0t", $time);

            if (a_rx_valid) begin
                a_rx_cnt  <= a_rx_cnt + 1;
                a_last_rx <= a_rx_data;
            end
            if (b_rx_valid) begin
                b_rx_cnt  <= b_rx_cnt + 1;
                b_last_rx <= b_rx_data;
            end
            if (c_rx_valid) begin
                c_rx_cnt  <= c_rx_cnt + 1;
                c_last_rx <= c_rx_data;
            end
        end
    end

    // Send simultaneously on A and B and verify both sides decode accurately
    task run_full_duplex;
        input [7:0] byte_a_to_b;
        input [7:0] byte_b_to_a;
        integer exp_a_cnt;
        integer exp_b_cnt;
        begin
            exp_a_cnt = a_rx_cnt + 1;
            exp_b_cnt = b_rx_cnt + 1;

            @(negedge clk);
            a_tx_data = byte_a_to_b;
            b_tx_data = byte_b_to_a;
            a_tx_start = 1'b1;
            b_tx_start = 1'b1;
            @(posedge clk);
            @(negedge clk);
            a_tx_start = 1'b0;
            b_tx_start = 1'b0;

            while (a_tx_busy || b_tx_busy) begin
                @(posedge clk);
                #1;
            end

            if (b_rx_cnt !== exp_b_cnt || b_last_rx !== byte_a_to_b) begin
                $fatal(1, "FAIL: A->B expected 0x%02h (cnt %0d), got 0x%02h (cnt %0d)",
                       byte_a_to_b, exp_b_cnt, b_last_rx, b_rx_cnt);
            end
            if (a_rx_cnt !== exp_a_cnt || a_last_rx !== byte_b_to_a) begin
                $fatal(1, "FAIL: B->A expected 0x%02h (cnt %0d), got 0x%02h (cnt %0d)",
                       byte_b_to_a, exp_a_cnt, a_last_rx, a_rx_cnt);
            end
        end
    endtask

    // Send one byte through 57,600-baud loopback instance C
    task run_baud57600_byte;
        input [7:0] test_byte;
        integer exp_c_cnt;
        begin
            exp_c_cnt = c_rx_cnt + 1;

            @(negedge clk);
            c_tx_data  = test_byte;
            c_tx_start = 1'b1;
            @(posedge clk);
            @(negedge clk);
            c_tx_start = 1'b0;

            while (c_tx_busy) begin
                @(posedge clk);
                #1;
            end

            if (c_rx_cnt !== exp_c_cnt || c_last_rx !== test_byte) begin
                $fatal(1, "FAIL: 57600-baud loopback expected 0x%02h (cnt %0d), got 0x%02h (cnt %0d)",
                       test_byte, exp_c_cnt, c_last_rx, c_rx_cnt);
            end
        end
    endtask

    // Send one byte from A -> B for the exhaustive 256-byte sweep
    task run_sweep_byte;
        input [7:0] test_byte;
        integer exp_b_cnt;
        begin
            exp_b_cnt = b_rx_cnt + 1;

            @(negedge clk);
            a_tx_data = test_byte;
            a_tx_start = 1'b1;
            @(posedge clk);
            @(negedge clk);
            a_tx_start = 1'b0;

            while (a_tx_busy) begin
                @(posedge clk);
                #1;
            end

            if (b_rx_cnt !== exp_b_cnt || b_last_rx !== test_byte) begin
                $fatal(1, "FAIL: 256-byte sweep expected 0x%02h (cnt %0d), got 0x%02h (cnt %0d)",
                       test_byte, exp_b_cnt, b_last_rx, b_rx_cnt);
            end
        end
    endtask

    integer i;

    initial begin
        $dumpfile("tb_uart_top.vcd");
        $dumpvars(0, tb_uart_top);

        rst        = 1'b1;
        a_tx_data  = 8'h00;
        a_tx_start = 1'b0;
        b_tx_data  = 8'h00;
        b_tx_start = 1'b0;
        c_tx_data  = 8'h00;
        c_tx_start = 1'b0;

        repeat (5) @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        repeat (5) @(posedge clk);

        // 1. Simultaneous full-duplex transfer (8 bytes each direction at 115,200 baud)
        for (i = 0; i < 8; i = i + 1) begin
            run_full_duplex(8'hA0 + i[7:0], 8'h50 + i[7:0]);
        end

        // 2. Non-default parameter check (57,600 baud loopback)
        run_baud57600_byte(8'h00);
        run_baud57600_byte(8'h55);
        run_baud57600_byte(8'hAA);
        run_baud57600_byte(8'hFF);

        // Pause VCD dump so the 256-byte exhaustive sweep runs fast and keeps VCD compact
        $dumpoff;

        // 3. Exhaustive 256-byte loopback sweep (0x00 through 0xFF)
        for (i = 0; i < 256; i = i + 1) begin
            run_sweep_byte(i[7:0]);
        end

        $display("PASS: tb_uart_top verified 8-byte full-duplex, 57600-baud parameterization (4 bytes), and full 256-byte (0x00-0xFF) sweep with 0 errors.");
        $finish;
    end

endmodule
