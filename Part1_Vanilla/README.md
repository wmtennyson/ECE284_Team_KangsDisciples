# Part1_Vanilla

Project Part 1, Steps 1 to 4. The FPGA report (Step 5) goes in [Part4_docs](../Part4_docs/), and the +alpha work (Step 6) is in [Part3_Alphas](../Part3_Alphas/).

## What is here

- [software/](software/): VGG16 quantization-aware training (Step 1), the integer reference tensors and the vector generator.
- [hardware/](hardware/): the RTL core, its testbench, the simulation files and the Quartus mapping (Steps 2 to 4).
- [verification/](verification/): an extra cocotb testbench for the same RTL. It is not part of the required structure and is not needed to grade Part 1.

Each subfolder has a README with the details.
