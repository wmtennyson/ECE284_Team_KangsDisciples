# Part1_Vanilla/hardware/sim

TAs compile and run from this folder: `iveri filelist`, then `irun`.

## What is here

- `filelist`: every design file plus `../verilog/core_tb.v`, one per line, as paths relative to this folder.
- `input.txt`: input activations for the squeezed layer (8 input channels).
- `weight.txt`: the weights for all 9 kernel positions, in one file.
- `psum.txt`: the expected output after accumulation and ReLU.
- `regression_test.sh`: our regression script (real data plus random seeds).
- `core_tb.vcd`: a waveform dump from a previous run.

`input.txt`, `weight.txt` and `psum.txt` are written from the trained model by the notebook in [../../software](../../software/). `core_tb.v` opens them by name only, so the simulation must run from this folder.

## File names

The template expects `activation.txt` and nine `weight_kij0.txt` to `weight_kij8.txt` files, because TAs may replace the text files with their own files of those names. Our testbench reads `input.txt` and a single packed `weight.txt` instead.
