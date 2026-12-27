RTL = rtl/uart_tx.v rtl/uart_rx.v

test:
	mkdir -p build
	iverilog -g2012 -Wall -o build/uart.vvp $(RTL) tb/uart_tb.v
	cd build && vvp -n uart.vvp +vcd

lint:
	verilator --lint-only -Wall -Wno-WIDTH rtl/uart_tx.v
	verilator --lint-only -Wall -Wno-WIDTH rtl/uart_rx.v

synth:
	yosys -Q -p "read_verilog rtl/uart_tx.v; synth_ice40 -top uart_tx; check -assert; stat"
	yosys -Q -p "read_verilog rtl/uart_rx.v; synth_ice40 -top uart_rx; check -assert; stat"

bugs:
	sh break_it.sh

clean:
	rm -rf build

.PHONY: test lint synth bugs clean
