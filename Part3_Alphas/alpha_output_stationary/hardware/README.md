# alpha_output_stationary/hardware

```
hardware/
├── verilog/      every design file
├── sim/          cocotb testbench.py, helpers.py, instructions.py and makefile
└── synth/        synthesis.sh and the Quartus reports
```

It works on its own, without files from other parts. The testbench reads its data from `../../software/*.npy`.

```
cd Part3_Alphas/alpha_output_stationary/hardware/sim
make
```

This alpha uses cocotb (Python) for its testbench, so it has no `core_tb.v` or `filelist`.

Synthesis, from anywhere on UCSD LinuxCloud: `Part3_Alphas/alpha_output_stationary/hardware/synth/synthesis.sh`. It writes the reports to `synth/quartus_reports/`.
