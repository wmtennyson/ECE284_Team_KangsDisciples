# Alpha 5 · 2:4 structured sparsity

- **Idea**: keep at most two nonzero weights in each group of four input channels, and store only the nonzero weights, so a smaller array does the same layer.
- **Type**: software and hardware.
- **Files**: `software/` has the pruning and fine-tuning notebook, the models, the dense and pruned checkpoints, and the vector generators. `hardware/verilog/` has the design and `core_tb.v`. `hardware/sim/` has `filelist`, `regression_test.sh`, the dense data in `sys_data/` and the compressed data in `sys_data_nm/`. `hardware/synth/` has the Quartus script and reports. `final_trained_model` at the top of this folder is a link to `software/final_trained_model`.
- **How to run**: open `software/VGGNet_NM_Sparsity.ipynb` for the software. For the hardware, `cd hardware/sim`, `iveri filelist`, `irun` (dense build). `regression_test.sh 10 nm` runs the 2:4 compressed build.
- **Result**: the pruned model reaches 92.35% test accuracy (`VGG16_quant_8x8_2to4_NM_92.35_model.pth`). In hardware, all 16 output pixels match and the testbench prints "No error detected".
