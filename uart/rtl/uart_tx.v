// UART transmitter: 1 start bit, 8 data bits (lowest bit first), 1 stop bit.
//
// Pulse `start` for one clock while `busy` is low to send `data`.
// `start` is ignored while a byte is being sent.
module uart_tx #(
    parameter CLKS_PER_BIT = 868            // clock frequency / baud rate
) (
    input  wire       clk,
    input  wire       rst,                  // synchronous, active high
    input  wire       start,
    input  wire [7:0] data,
    output wire       tx,
    output reg        busy
);
    reg [$clog2(CLKS_PER_BIT)-1:0] clk_count;
    reg [3:0] bit_index;
    reg [9:0] frame;                        // {stop, data, start}

    // The line always shows the lowest bit. Ones are shifted in from the top,
    // so the line rests high when nothing is being sent.
    assign tx = frame[0];

    always @(posedge clk) begin
        if (rst) begin
            frame     <= 10'h3FF;
            busy      <= 1'b0;
            clk_count <= 0;
            bit_index <= 0;
        end else if (!busy) begin
            if (start) begin
                frame     <= {1'b1, data, 1'b0};
                busy      <= 1'b1;
                clk_count <= 0;
                bit_index <= 0;
            end
        end else if (clk_count == CLKS_PER_BIT - 1) begin
            clk_count <= 0;
            frame     <= {1'b1, frame[9:1]};
            if (bit_index == 9)
                busy <= 1'b0;
            else
                bit_index <= bit_index + 1'b1;
        end else begin
            clk_count <= clk_count + 1'b1;
        end
    end
endmodule
