# UART in Verilog

A small circuit that sends and receives serial data, one byte at a time. It uses the common 8N1 format: 1 start bit, 8 data bits, 1 stop bit.

![Simulated transfer of the byte 0xA5, showing tx, busy and valid](images/waveform.svg)

This is the byte `0xA5` in simulation. The lowest bit goes first, and `valid` pulses during the stop bit.

## How it works

**Transmitter** ([uart_tx.v](rtl/uart_tx.v)): loads the start bit, data and stop bit into a 10-bit shift register, then sends one bit every `CLKS_PER_BIT` clocks.

**Receiver** ([uart_rx.v](rtl/uart_rx.v)): a state machine that finds the start bit and reads each bit near its middle, where the signal is steady.

```mermaid
stateDiagram-v2
  IDLE --> START: line goes low
  START --> IDLE: high again, so a glitch
  START --> DATA: still low after half a bit
  DATA --> STOP: 8 bits read
  STOP --> IDLE: stop bit is high, byte is valid
  STOP --> WAIT_HIGH: stop bit is low, frame error
  WAIT_HIGH --> IDLE: line goes high
```

The input passes through two flip-flops first, because it isn't timed to this circuit's clock.

Set `CLKS_PER_BIT` to clock frequency ÷ baud rate. The default, 868, gives 115200 baud from a 100 MHz clock.

## Tests

The testbench checks its own results:

- the transmitted signal on every clock, for four bytes
- all 256 byte values, sent back to back
- a sender running 3% fast or 3% slow
- a short glitch, a missing stop bit, and a reset in the middle of a byte
- a second start request while a byte is being sent

`make bugs` checks the tests themselves. It adds 8 bugs to the design, one at a time, and the testbench must fail for each.

```sh
make test    # needs Icarus Verilog
make bugs
make lint    # needs Verilator
make synth   # needs Yosys
```

## Size

Yosys results for a Lattice iCE40 FPGA, with the default settings:

| Module | Look-up tables | Flip-flops |
|---|---|---|
| Transmitter | 33 | 24 |
| Receiver | 49 | 38 |

## Limits

- Tested in simulation only, not yet on an FPGA board.
- No parity bit and no FIFO, so each received byte must be read before the next one arrives.
- The receiver reads each bit once, so noise at that moment can flip a bit.
