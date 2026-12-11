# Alpha 1 · Reconfigurable WS/OS dataflow

- **Idea**: the same 8x8 array can run either weight-stationary (the vanilla dataflow) or output-stationary, chosen by a mode signal (`mode_os`).
- **Type**: hardware.
- **Files**: `hardware/verilog/` has the full design. `hardware/sim/` has a cocotb testbench (`testbench.py`, `helpers.py`, `instructions.py`) and its `makefile`. `software/` has the integer arrays the testbench checks against (`x_int.npy`, `w_int.npy`, `psum_int.npy`).
- **How to run**: this alpha has a cocotb testbench instead of `core_tb.v` and `filelist`. With cocotb and Icarus Verilog installed, `cd hardware/sim` and run `make`.
- **Result**: `make` reports `TESTS=1 PASS=1 FAIL=0` for `testbench.test_core`, which runs the layer in both modes and compares with `psum_int.npy`.
