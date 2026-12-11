# Integrated build

- **Idea**: combine the hardware alphas in one implementation.
- **Type**: hardware.
- **Files**: `hardware/verilog/` has the design and the testbenches (`core_tb.v`, `core_tiled_tb.v`, `core_batch_tb.v`). `hardware/sim/` has `filelist`, `filelist_tiled`, `regression_test.sh` and the data in `sys_data/`. `hardware/synth/` has `synthesis_integrated.sh` and the Quartus reports in `dense_reports/` and `sparse_reports/`. `software/` has the generators for dense, sparse and tiled cases.
- **How to run**: `cd hardware/sim`, `iveri filelist`, `irun`.
- **Result**: all 16 output pixels match and the testbench prints "No error detected".
