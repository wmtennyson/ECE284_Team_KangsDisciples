# Part 2 · Differential frame processing

The testbench checks reconstructed convolution outputs for four video frames. The reference frame uses two nibble passes. Each of the other three frames uses one signed-delta pass. Across nine kernel positions this gives 45 differential passes versus 72 conventional passes.

Run `iveri filelist` followed by `irun` from [sim/](sim/). The filelist references the local [RTL](verilog/).
