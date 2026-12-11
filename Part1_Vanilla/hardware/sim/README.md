# Part1_Vanilla/hardware/sim

TAs compile and run from this folder: `iveri filelist`, then `irun`.

## What is here

- `filelist`: every design file plus `../verilog/core_tb.v`, one per line, as paths relative to this folder.
- `activation.txt`: input activations for the squeezed layer (36 lines, one per padded 6x6 pixel, 8 channels of 4 bits each).
- `weight_kij0.txt` to `weight_kij8.txt`: the weights for each of the 9 kernel positions (8 lines each, one per output channel).
- `psum.txt`: the expected output after accumulation in the SFU and ReLU (16 lines, one per 4x4 output pixel).
- `regression_test.sh`: our regression script (the real data plus random seeds from `../../software/gen_random.py`).
- `core_tb.vcd`: a waveform dump from a previous run.

Each text file starts with three comment lines, as in HW7. The notebook in [../../software](../../software/) writes them from the trained model.

## File names

These are the template's file names, so TAs can replace them with their own files of the same names. `core_tb.v` opens them by name only (`activation.txt`, `weight_kij<k>.txt` for k = 0 to 8, `psum.txt`), so the simulation must run from this folder.

## What the testbench checks

For each of the 16 output pixels it prints:

- `PMEM writeback Data matched`: the psum stored back in the psum SRAM after accumulation and ReLU.
- `output featuremap Data matched`: the SFU output for the final output feature map.

It ends with `No error detected`.
