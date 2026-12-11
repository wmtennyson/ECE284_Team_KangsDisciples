# Differential simulation

`gen_diff.py` reads `X0.txt` through `X3.txt` and `w_int.npy`. It computes clipped four-bit frame deltas on the host and writes the nibble, delta, kernel weight and expected-output files. The testbench compares the reconstructed frames against `y0.txt` through `y3.txt`.
