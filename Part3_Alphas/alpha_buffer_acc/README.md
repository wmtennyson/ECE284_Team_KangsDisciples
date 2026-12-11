# Alpha 3 · Buffer accumulation

- **Idea**: accumulate partial sums in a local buffer before ReLU and writeback, instead of writing every psum to the psum SRAM and reading it back.
- **Type**: hardware.
- **Files**: `hardware/verilog/` has the design and `core_tb.v`. `hardware/sim/` has `filelist`, `regression_test.sh` and the data (`input.txt`, `weight.txt`, `psum.txt`). `hardware/synth/` has the Quartus script and reports. `software/gen_random.py` writes random test cases.
- **How to run**: `cd hardware/sim`, `iveri filelist`, `irun`.
- **Result**: all 16 output pixels match and the testbench prints "No error detected". The run finishes at 607.8 ns of simulated time, against 1986.3 ns for the vanilla testbench on the same data.
