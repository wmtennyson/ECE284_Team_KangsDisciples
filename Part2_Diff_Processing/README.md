# Part2_Diff_Processing

Project Part 2: differential input processing for video frames.

## What is here

- [verilog/](verilog/): the full design, extended from `Part1_Vanilla/hardware`, and a new `core_tb.v` for this part.
- [sim/](sim/): `filelist`, the stimulus and expected-output files, and `gen_diff.py`, which generates them.

## What the design computes

All passes use the same weights W, loaded into the PEs once and never reloaded.

1. **Y0 = W × X0** at 8-bit precision, in two passes: Y0 = 16 × (W × X0_high) + (W × X0_low).
2. **ΔXi = Xi − X0** for i = 1, 2, 3, one pass each.
3. **Yi = Y0 + W × ΔXi**: the raw convolution outputs (psums), with no ReLU.

## Where ΔXi is computed

On the host: `sim/gen_diff.py` computes ΔXi = Xi − X0, saturated to signed 4 bits, and writes it to `dx1.txt` to `dx3.txt`. The testbench reads those files, emulating the host or DRAM. The RTL does not compute ΔXi.

## How to run

```
cd Part2_Diff_Processing/sim
iveri filelist
irun
```

It compiles with no errors. All 256 output values of Y0, Y1, Y2 and Y3 match the expected files, and the testbench prints the pass and cycle counts.

## Pass and cycle counts from our simulation

| Method | Passes | Array cycles |
|---|---|---|
| Conventional (2 per frame × 4 frames × 9 kij) | 72 | 80,784 (1,122 per pass) |
| Differential (2 for X0 + 1 per ΔX, × 9 kij) | 45 | 50,490 |

The differential run also uses 33,034 SFU cycles.

## Accuracy

From `gen_diff.py` on the provided frames: Y1 to Y3 have a max error of 0 (MSE 0) against W × Xi computed with the full 8-bit Xi, because no ΔXi value saturates at 4 bits (0.00% for each frame). The accuracy analysis is also in our report in `Part4_docs`.
