// Self-checking testbench. Exits with an error if any check fails.
`timescale 1ns / 1ps

module uart_tb;
    localparam CLKS_PER_BIT = 16;
    localparam real CLK_NS  = 10.0;
    localparam real BIT_NS  = CLKS_PER_BIT * CLK_NS;

    reg clk = 0;
    always #(CLK_NS / 2) clk = ~clk;

    reg        rst = 1;
    reg        start = 0;
    reg  [7:0] tx_data = 0;
    wire       tx, busy;

    reg        loopback = 0;                // 1: tx drives rx, 0: the test does
    reg        line = 1;
    wire       rx = loopback ? tx : line;
    wire [7:0] rx_data;
    wire       valid, frame_error;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst(rst), .start(start), .data(tx_data), .tx(tx), .busy(busy));
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rst(rst), .rx(rx), .data(rx_data), .valid(valid), .frame_error(frame_error));

    integer   checks = 0, failures = 0;
    integer   valid_count = 0, error_count = 0;
    reg [7:0] last_byte = 0;

    always @(posedge clk) begin
        if (valid) begin
            valid_count = valid_count + 1;
            last_byte   = rx_data;
        end
        if (frame_error) error_count = error_count + 1;
    end

    task check(input ok, input [40*8-1:0] what);
        begin
            checks = checks + 1;
            if (ok !== 1'b1) begin
                failures = failures + 1;
                $display("FAIL at %0t: %0s", $time, what);
            end
        end
    endtask

    task clocks(input integer n);
        begin repeat (n) @(negedge clk); end
    endtask

    task clear_counts;
        begin valid_count = 0; error_count = 0; end
    endtask

    // Start one byte. Returns at the falling clock edge just after it begins.
    task send(input [7:0] value);
        begin
            tx_data = value; start = 1;
            clocks(1);
            start = 0;
        end
    endtask

    // Drive the receiver directly, with a chosen bit length and stop bit.
    task drive(input [7:0] value, input real bit_ns, input stop);
        integer i;
        begin
            line = 0; #(bit_ns);
            for (i = 0; i < 8; i = i + 1) begin
                line = value[i]; #(bit_ns);
            end
            line = stop; #(bit_ns);
        end
    endtask

    // Check the transmitted line on every clock of a frame.
    task check_waveform(input [7:0] value);
        reg [9:0] expected;
        integer c;
        begin
            expected = {1'b1, value, 1'b0};
            send(value);
            for (c = 0; c < 10 * CLKS_PER_BIT; c = c + 1) begin
                check(tx === expected[c / CLKS_PER_BIT], "tx level during frame");
                check(busy === 1'b1, "busy during frame");
                clocks(1);
            end
            check(busy === 1'b0, "busy drops after 10 bits");
            check(tx === 1'b1, "line rests high");
        end
    endtask

    integer n;
    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("uart.vcd");
            $dumpvars(0, uart_tb);
        end
        clocks(3); rst = 0; clocks(2);
        check(tx === 1'b1 && busy === 1'b0, "idle after reset");

        $display("1. transmitter waveform");
        check_waveform(8'hA5);
        check_waveform(8'h00);
        check_waveform(8'hFF);
        check_waveform(8'h01);

        $display("2. all 256 bytes, back to back, transmitter to receiver");
        loopback = 1; clocks(4); clear_counts;
        for (n = 0; n < 256; n = n + 1) begin
            send(n[7:0]);
            while (busy) clocks(1);
            check(valid_count == n + 1, "one byte received");
            check(last_byte === n[7:0], "byte matches");
        end
        check(error_count == 0, "no frame errors");

        $display("3. start is ignored while busy");
        clear_counts;
        send(8'h3C); clocks(40); send(8'hFF);
        while (busy) clocks(1);
        clocks(12 * CLKS_PER_BIT);
        check(valid_count == 1 && last_byte === 8'h3C, "only first byte sent");

        $display("4. sender 3%% fast and 3%% slow");
        loopback = 0; clocks(4); clear_counts;
        for (n = 0; n < 256; n = n + 1) begin
            drive(n[7:0], BIT_NS * 0.97, 1'b1);
            #(BIT_NS);
            check(valid_count == 2 * n + 1 && last_byte === n[7:0], "fast sender");
            drive(~n[7:0], BIT_NS * 1.03, 1'b1);
            #(BIT_NS);
            check(valid_count == 2 * n + 2 && last_byte === ~n[7:0], "slow sender");
        end
        check(error_count == 0, "no frame errors with clock error");

        $display("5. short glitch is not a byte");
        clear_counts;
        clocks(1); line = 0; clocks(4); line = 1;
        #(12 * BIT_NS);
        check(valid_count == 0 && error_count == 0, "glitch ignored");

        $display("6. missing stop bit, then recovery");
        clear_counts;
        drive(8'h5A, BIT_NS, 1'b0);
        #(30 * BIT_NS);
        check(valid_count == 0, "bad frame gives no byte");
        check(error_count == 1, "bad frame gives one error");
        line = 1; #(2 * BIT_NS);
        drive(8'hC3, BIT_NS, 1'b1);
        #(BIT_NS);
        check(valid_count == 1 && last_byte === 8'hC3, "next byte received");

        $display("7. reset in the middle of a byte");
        loopback = 1; clocks(4); clear_counts;
        send(8'h00); clocks(50);
        rst = 1; clocks(1);
        check(tx === 1'b1 && busy === 1'b0, "reset stops transmitter");
        clocks(2); rst = 0;
        clocks(12 * CLKS_PER_BIT);
        check(valid_count == 0 && error_count == 0, "no byte after reset");
        send(8'h96);
        while (busy) clocks(1);
        check(valid_count == 1 && last_byte === 8'h96, "works after reset");

        $display("%0d checks, %0d failures", checks, failures);
        if (failures != 0) $fatal(1, "TESTS FAILED");
        $display("ALL TESTS PASSED");
        $finish;
    end

    initial begin
        #(20_000_000) $fatal(1, "TIMEOUT");
    end
endmodule
