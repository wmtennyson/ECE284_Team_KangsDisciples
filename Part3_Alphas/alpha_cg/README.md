# Alpha 4 · Clock gating

- **Idea**: gate the clocks of L0, the MAC array, OFIFO and the SFU when they have no work.
- **Type**: hardware.
- **Files**: `hardware/verilog/` has the design and `core_tb.v`. `hardware/sim/` has `filelist`, `regression_test.sh` and the data in `sys_data/`. `hardware/sim/test/` has the duty-cycle and trace monitors and their scripts. `software/gen_random.py` writes random test cases.
- **How to run**: `cd hardware/sim`, `iveri filelist`, `irun`.
- **Result**: all 16 output pixels match and the testbench prints "No error detected", with the same cycle count as the vanilla design.
