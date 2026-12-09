IVERILOG  := iverilog
VVP       := vvp
VERILATOR := verilator
IVFLAGS   := -g2001 -Wall

RTL_BAUD  := rtl/baud_gen.v
RTL_TX    := rtl/uart_tx.v
RTL_RX    := rtl/uart_rx.v
RTL_TOP   := rtl/uart_top.v
RTL_ALL   := $(RTL_BAUD) $(RTL_TX) $(RTL_RX) $(RTL_TOP)

.PHONY: all lint test sim_baud sim_tx sim_rx sim_top clean

all: lint test

lint:
	$(VERILATOR) --lint-only -Wall --top-module uart_top $(RTL_ALL)

test: sim_baud sim_tx sim_rx sim_top

sim_baud:
	$(IVERILOG) $(IVFLAGS) -o tb_baud_gen.vvp $(RTL_BAUD) tb/tb_baud_gen.v
	$(VVP) tb_baud_gen.vvp

sim_tx:
	$(IVERILOG) $(IVFLAGS) -o tb_uart_tx.vvp $(RTL_BAUD) $(RTL_TX) tb/tb_uart_tx.v
	$(VVP) tb_uart_tx.vvp

sim_rx:
	$(IVERILOG) $(IVFLAGS) -o tb_uart_rx.vvp $(RTL_BAUD) $(RTL_RX) tb/tb_uart_rx.v
	$(VVP) tb_uart_rx.vvp

sim_top:
	$(IVERILOG) $(IVFLAGS) -o tb_uart_top.vvp $(RTL_ALL) tb/tb_uart_top.v
	$(VVP) tb_uart_top.vvp

clean:
	rm -f *.vvp *.vcd
