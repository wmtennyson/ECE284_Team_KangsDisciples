# Part1_Vanilla/hardware/verilog

Every Verilog file of the core, plus the testbench:

- `core.sv`, `corelet.sv`
- `mac.v`, `mac_tile.v`, `mac_row.v`, `mac_array.v`
- `l0.v`, `ofifo.v`, `fifo_depth64.v`, `fifo_depth8.v`, `fifo_mux_2_1.v`, `fifo_mux_8_1.v`, `fifo_mux_16_1.v`
- `sram_w2048.v` (the behavioral SRAM used by `core.sv`) and `sram_128b_w2048.v` (not used by the current design)
- `sfu.sv` (the special function unit: accumulation and ReLU)
- `core_tb.v`

Every file in this folder is listed in `../sim/filelist`.
