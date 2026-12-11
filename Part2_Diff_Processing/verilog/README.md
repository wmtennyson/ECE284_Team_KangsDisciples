# Part2_Diff_Processing/verilog

- Every design file, including unchanged ones such as the SRAM model (`sram_w2048.v`). This part compiles without any files from `Part1_Vanilla`.
- `core_tb.v`: the testbench for this part. It is different from the `Part1_Vanilla` testbench: it runs the four-frame differential test, checks Y0 to Y3 and prints the pass and cycle counts.

Every file in this folder is listed in `../sim/filelist`.
