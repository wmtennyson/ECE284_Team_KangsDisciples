# Alpha 6 · On-chip controller

- **Idea**: move the tile loops from the testbench into an on-chip FSM (`ctrl.sv`) that sequences tiled dense and sparse layers.
- **Type**: hardware.
- **Files**: `hardware/verilog/` has the design (`ctrl.sv`, `core_ctrl.sv` and the rest) and the testbenches (`core_tb.v`, `core_tiled_tb.v`, `core_batch_tb.v`). `hardware/sim/` has `filelist`, `filelist_tiled`, `regression_test.sh` and the data in `sys_data/`. `hardware/sim/test/` has the trace monitor, trace tools and the NLP batch runner. `hardware/synth/` has a Quartus setup. `software/` has the generators for dense, sparse and tiled cases.
- **How to run**: `cd hardware/sim`, `iveri filelist`, `irun` for the base layer. `filelist_tiled` builds the tiled testbench, which `regression_test.sh` uses.
- **Result**: all 16 output pixels match and the testbench prints "No error detected".
