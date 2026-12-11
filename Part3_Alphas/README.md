# Part3_Alphas

Project Part 1, Step 6: +alpha.

## What is here

One folder per alpha. The alpha numbers follow our progress report. The integrated build combines the individual hardware optimizations.

| Alpha | Folder | Type |
|---|---|---|
| 1 · Reconfigurable WS/OS dataflow | [alpha_output_stationary](alpha_output_stationary/) | hardware |
| 2 · Instruction scheduling | [alpha_inst_scheduling](alpha_inst_scheduling/) | hardware |
| 3 · Buffer accumulation | [alpha_buffer_acc](alpha_buffer_acc/) | hardware |
| 4 · Clock gating | [alpha_cg](alpha_cg/) | hardware |
| 5 · 2:4 structured sparsity | [alpha_nm](alpha_nm/) | software and hardware |
| 6 · On-chip controller | [alpha_ctrl](alpha_ctrl/) | hardware |
| 7 · NLP mapping | [alpha_nlp](alpha_nlp/) | software (runs on the alpha 6 hardware) |
| Combined · Integrated build | [alpha_integrated](alpha_integrated/) | hardware |

Each alpha folder has up to two subfolders:

- `software/`: notebooks and scripts.
- `hardware/`: `verilog/` and `sim/`, set up like `Part1_Vanilla/hardware`. Each one has every design file it needs and runs on its own from `sim/`. Some also have `synth/` with the Quartus script and reports.

Each alpha folder has a README with the idea, its files, how to run it and the result.

Alphas added after our poster session are mentioned in the report.
