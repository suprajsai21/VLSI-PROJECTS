#!/bin/sh
# Adds one bug at a time to a copy of the design. The testbench must fail each time.
cd "$(dirname "$0")" || exit 1
missed=0
try() {  # name, file, sed edit
    rm -rf build/bug; mkdir -p build/bug; cp rtl/*.v build/bug/
    sed -i "$3" "build/bug/$2"
    if cmp -s "rtl/$2" "build/bug/$2"; then echo "NOT APPLIED: $1"; missed=1; return; fi
    iverilog -g2012 -o build/bug.vvp build/bug/*.v tb/uart_tb.v || { echo "DID NOT COMPILE: $1"; missed=1; return; }
    if vvp -n build/bug.vvp >/dev/null 2>&1; then echo "MISSED: $1"; missed=1; else echo "caught: $1"; fi
}
try "transmit bit one clock short"  uart_tx.v 's/CLKS_PER_BIT - 1)/CLKS_PER_BIT - 2)/'
try "no stop bit"                   uart_tx.v "s/bit_index == 9/bit_index == 8/"
try "start accepted while busy"     uart_tx.v 's/else if (!busy) begin/else if (!busy || start) begin/'
try "receive bits in wrong order"   uart_rx.v 's/{rx_sync, shift\[7:1\]}/{shift[6:0], rx_sync}/'
try "sample at the bit edge"        uart_rx.v 's|CLKS_PER_BIT / 2 - 1|0|'
try "no glitch check"               uart_rx.v 's/rx_sync ? IDLE : DATA/DATA/'
try "stop bit not checked"          uart_rx.v 's/if (rx_sync) begin/if (1) begin/'
try "no wait after frame error"     uart_rx.v 's/<= WAIT_HIGH/<= IDLE/'
exit $missed
