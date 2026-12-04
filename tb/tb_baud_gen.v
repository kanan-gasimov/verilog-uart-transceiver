`timescale 1ns / 1ps

module tb_baud_gen;

    localparam integer CLK_FREQ         = 50_000_000;
    localparam integer BAUD_RATE        = 115_200;
    localparam integer OVERSAMPLE       = 16;
    localparam integer EXPECTED_DIVISOR = 27;
    localparam integer NUM_TICKS_CHECK  = 20;

    reg  clk;
    reg  rst;
    wire tick_16x;

    baud_gen #(
        .CLK_FREQ (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE),
        .OVERSAMPLE(OVERSAMPLE)
    ) dut (
        .clk(clk),
        .rst(rst),
        .tick_16x(tick_16x)
    );

    // 50 MHz clock -> 20 ns period (10 ns half-period)
    initial clk = 1'b0;
    always #10 clk = ~clk;

    integer cycle_cnt;
    integer tick_cnt;
    reg prev_tick;

    initial begin
        $dumpfile("tb_baud_gen.vcd");
        $dumpvars(0, tb_baud_gen);

        rst       = 1'b1;
        cycle_cnt = 0;
        tick_cnt  = 0;
        prev_tick = 1'b0;

        // 1. Verify reset holds tick_16x low
        repeat (3) begin
            @(posedge clk);
            #1;
            if (tick_16x !== 1'b0) begin
                $fatal(1, "FAIL: tick_16x asserted during reset at t=%0t", $time);
            end
        end

        // Release reset cleanly on negedge
        @(negedge clk);
        rst = 1'b0;

        // 2. Verify exact period (27 clocks) and 1-cycle pulse width across 20 ticks
        while (tick_cnt < NUM_TICKS_CHECK) begin
            @(posedge clk);
            #1;
            cycle_cnt = cycle_cnt + 1;

            if (tick_16x === 1'b1) begin
                if (prev_tick === 1'b1) begin
                    $fatal(1, "FAIL: tick_16x stayed high for >1 cycle at t=%0t", $time);
                end
                if (cycle_cnt !== EXPECTED_DIVISOR) begin
                    $fatal(1, "FAIL: expected %0d cycles between ticks, got %0d at t=%0t", EXPECTED_DIVISOR, cycle_cnt, $time);
                end
                tick_cnt  = tick_cnt + 1;
                cycle_cnt = 0;
            end else if (cycle_cnt > EXPECTED_DIVISOR) begin
                $fatal(1, "FAIL: timeout waiting for tick_16x (>%0d cycles) at t=%0t",
                       EXPECTED_DIVISOR, $time);
            end

            prev_tick = tick_16x;
        end

        // 3. Verify mid-count synchronous reset restarts the 27-cycle period
        repeat (10) @(posedge clk);
        @(negedge clk);
        rst = 1'b1;
        @(posedge clk);
        #1;
        if (tick_16x !== 1'b0) begin
            $fatal(1, "FAIL: tick_16x high during mid-run reset at t=%0t", $time);
        end

        @(negedge clk);
        rst = 1'b0;
        cycle_cnt = 0;

        while (tick_16x !== 1'b1) begin
            @(posedge clk);
            #1;
            cycle_cnt = cycle_cnt + 1;
            if (cycle_cnt > EXPECTED_DIVISOR + 1) begin
                $fatal(1, "FAIL: timeout after mid-run reset at t=%0t", $time);
            end
        end

        if (cycle_cnt !== EXPECTED_DIVISOR) begin
            $fatal(1, "FAIL: post-reset tick arrived after %0d cycles (expected %0d)", cycle_cnt, EXPECTED_DIVISOR);
        end

        $display("PASS: tb_baud_gen verified %0d ticks at exact %0d-cycle period + mid-run reset.", NUM_TICKS_CHECK, EXPECTED_DIVISOR);
        $finish;
    end

endmodule
