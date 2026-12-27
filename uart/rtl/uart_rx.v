// UART receiver: 1 start bit, 8 data bits (lowest bit first), 1 stop bit.
//
// `valid` is high for one clock when `data` holds a new byte.
// `frame_error` is high for one clock when the stop bit is missing.
module uart_rx #(
    parameter CLKS_PER_BIT = 868            // clock frequency / baud rate
) (
    input  wire       clk,
    input  wire       rst,                  // synchronous, active high
    input  wire       rx,
    output reg  [7:0] data,
    output reg        valid,
    output reg        frame_error
);
    localparam IDLE      = 3'd0;
    localparam START     = 3'd1;
    localparam DATA      = 3'd2;
    localparam STOP      = 3'd3;
    localparam WAIT_HIGH = 3'd4;

    // `rx` comes from outside this clock domain. Two flip-flops lower the
    // chance of metastability reaching the state machine.
    reg rx_meta, rx_sync;
    always @(posedge clk) begin
        if (rst) begin
            rx_meta <= 1'b1;
            rx_sync <= 1'b1;
        end else begin
            rx_meta <= rx;
            rx_sync <= rx_meta;
        end
    end

    reg [2:0] state;
    reg [$clog2(CLKS_PER_BIT)-1:0] clk_count;
    reg [2:0] bit_index;
    reg [7:0] shift;

    always @(posedge clk) begin
        if (rst) begin
            state       <= IDLE;
            clk_count   <= 0;
            bit_index   <= 0;
            shift       <= 0;
            data        <= 0;
            valid       <= 1'b0;
            frame_error <= 1'b0;
        end else begin
            valid       <= 1'b0;
            frame_error <= 1'b0;

            case (state)
                IDLE: begin
                    clk_count <= 0;
                    bit_index <= 0;
                    if (!rx_sync)
                        state <= START;
                end

                // Look again half a bit later. If the line is high, it was
                // only a glitch. If it is low, we are at the middle of the
                // start bit, so each later sample is at the middle of its bit.
                START: begin
                    if (clk_count == CLKS_PER_BIT / 2 - 1) begin
                        clk_count <= 0;
                        state     <= rx_sync ? IDLE : DATA;
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                DATA: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 0;
                        shift     <= {rx_sync, shift[7:1]};
                        bit_index <= bit_index + 1'b1;
                        if (bit_index == 7)
                            state <= STOP;
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        if (rx_sync) begin
                            data  <= shift;
                            valid <= 1'b1;
                            state <= IDLE;
                        end else begin
                            frame_error <= 1'b1;
                            state       <= WAIT_HIGH;
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                // After an error, a line that is still low is not a new byte.
                WAIT_HIGH: if (rx_sync) state <= IDLE;

                default: state <= IDLE;
            endcase
        end
    end
endmodule
