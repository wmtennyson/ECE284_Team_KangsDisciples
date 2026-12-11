# Alpha 2 · Instruction scheduling

- **Idea**: overlap operand loading, MAC execution and result transfers instead of running them one after another.
- **Type**: hardware. The schedule is in the testbench, which acts as the controller.
- **Files**: `hardware/verilog/` has the design and `core_tb.v`. `hardware/sim/` has `filelist`, `regression_test.sh` and the data in `sys_data/`. `hardware/synth/` has the Quartus script and reports. `software/gen_random.py` writes random test cases.
- **How to run**: `cd hardware/sim`, `iveri filelist`, `irun`.
- **Result**: all 16 output pixels match and the testbench prints "No error detected". The run finishes at 823.3 ns of simulated time, against 1986.3 ns for the vanilla testbench on the same data.
