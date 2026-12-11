# Part2_Diff_Processing/sim

TAs compile and run from this folder: `iveri filelist`, then `irun`. `core_tb.v` opens every file below by name only.

## What is here

- `filelist`: every design file plus `../verilog/core_tb.v`, as paths relative to this folder.
- `weight_kij0.txt` to `weight_kij8.txt`: the weights W.
- Stimulus: `x0_high.txt` and `x0_low.txt` (the high and low nibbles of X0), and `dx1.txt`, `dx2.txt`, `dx3.txt` (ΔX1 to ΔX3).
- Expected outputs: `y0.txt` (the golden Y0) and `y1.txt`, `y2.txt`, `y3.txt` (the reconstructed Y1 to Y3).
- `X0.txt` to `X3.txt`: the provided input frames (unsigned 8-bit values).
- `w_int.npy`: our trained integer weights, which `gen_diff.py` reads.
- `gen_diff.py`: reads the frames and the weights and writes the files above. It also prints the accuracy analysis: for each frame, the max error, MSE and SQNR of Yi against W × Xi with the full 8-bit Xi, and the fraction of ΔXi values that saturate at 4 bits.

To regenerate the files: `python3 gen_diff.py` from this folder.
