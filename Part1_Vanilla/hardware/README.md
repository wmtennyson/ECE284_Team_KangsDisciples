# Part1_Vanilla/hardware

Project Part 1, Steps 2 to 4.

## What is here

- [verilog/](verilog/): every design file and our completed `core_tb.v`.
- [sim/](sim/): `filelist`, the stimulus files (`activation.txt`, `weight_kij0.txt` to `weight_kij8.txt`) and the expected-output file (`psum.txt`).
- [synth/](synth/): the Quartus script and reports for mapping `corelet` onto the FPGA (used for the FPGA report in `Part4_docs`).

## Hierarchy

Our design files use the `.sv` extension for the top levels.

- `core.sv` is the top level. It contains `corelet.sv` and the SRAMs (`sram_w2048.v`): the activation and weight SRAM, and the psum SRAM.
- `corelet.sv` contains everything else: L0 (`l0.v`), the 8x8 MAC array (`mac_array.v`, `mac_row.v`, `mac_tile.v`, `mac.v`), OFIFO (`ofifo.v`) and the special function unit (`sfu.sv`), which does accumulation and ReLU. There is no IFIFO: weights enter from the west through L0.

Only `corelet.sv` is mapped to the FPGA, so the SRAMs stay outside it.

## Testbench stages

`core_tb.v` drives the ports of `core.sv` and acts as the controller. It runs these stages:

1. Load weights and activations into the L1 scratchpad (the testbench emulates DRAM).
2. Load kernel data into the PE registers through L0.
3. Load activation data into L0.
4. Execute on the PEs.
5. Move psums to the L1 scratchpad through OFIFO.
6. Accumulate in the SFU and store back to the psum SRAM.
7. Apply ReLU in the SFU and store back to the psum SRAM.

## How to run

```
cd Part1_Vanilla/hardware/sim
iveri filelist
irun
```

It compiles with no errors and prints a "PMEM writeback Data matched" and an "output featuremap Data matched" line for each of the 16 output pixels, then "No error detected".

## Synthesis

From anywhere, on UCSD LinuxCloud:

```
Part1_Vanilla/hardware/synth/synthesis.sh
```

It maps `../verilog/corelet.sv` (with everything except the testbench, the SRAMs and `core`) onto the Cyclone IV GX EP4CGX150DF31I7AD with Quartus Prime 19.1, and writes the reports to `synth/quartus_reports/`.
