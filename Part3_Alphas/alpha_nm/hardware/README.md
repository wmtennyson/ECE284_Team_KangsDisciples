# alpha_nm/hardware

Set up like `Part1_Vanilla/hardware`:

```
hardware/
├── verilog/      every design file + core_tb.v
├── sim/
│   ├── filelist
│   ├── regression_test.sh
│   └── sys_data/, sys_data_nm/   dense and compressed data
└── synth/        synthesis.sh, the Quartus reports in quartus_reports/ and the 2:4 setups
```

It works on its own, without files from other parts. TAs run:

```
cd Part3_Alphas/alpha_nm/hardware/sim
iveri filelist
irun
```

`core_tb.v` opens its data files with paths relative to `sim/`, so the simulation must run from there.

`filelist` builds the dense design. The 2:4 compressed build is the same files compiled with the `SPARSE_NM=1` parameter on the data in `sys_data_nm/`; `regression_test.sh 10 nm` runs it.

Synthesis, from anywhere on UCSD LinuxCloud: `Part3_Alphas/alpha_nm/hardware/synth/synthesis.sh` (dense) or `SPARSE_NM=1 Part3_Alphas/alpha_nm/hardware/synth/synthesis.sh` (2:4). Both write to `synth/quartus_reports/`.
