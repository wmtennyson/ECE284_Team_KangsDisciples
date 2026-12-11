# alpha_buffer_acc/hardware

Set up like `Part1_Vanilla/hardware`:

```
hardware/
├── verilog/      every design file + core_tb.v
├── sim/
│   ├── filelist
│   ├── regression_test.sh
│   └── input.txt, weight.txt, psum.txt
└── synth/        synthesis.sh and the Quartus reports in quartus_reports/
```

It works on its own, without files from other parts. TAs run:

```
cd Part3_Alphas/alpha_buffer_acc/hardware/sim
iveri filelist
irun
```

`core_tb.v` opens its data files with paths relative to `sim/`, so the simulation must run from there.

Synthesis, from anywhere on UCSD LinuxCloud: `Part3_Alphas/alpha_buffer_acc/hardware/synth/synthesis.sh`. It writes the reports to `synth/quartus_reports/`.

`sim/compiled` and `sim/core_tb.vcd` are outputs of an earlier run.
