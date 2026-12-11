# alpha_integrated/hardware

Set up like `Part1_Vanilla/hardware`:

```
hardware/
├── verilog/      every design file + core_tb.v
├── sim/
│   ├── filelist
│   ├── regression_test.sh
│   └── sys_data/     input.txt, weight.txt, psum.txt
└── synth/        synthesis_integrated.sh and the reports in dense_reports/ and sparse_reports/
```

It works on its own, without files from other parts. TAs run:

```
cd Part3_Alphas/alpha_integrated/hardware/sim
iveri filelist
irun
```

`core_tb.v` opens its data files with paths relative to `sim/`, so the simulation must run from there.

`filelist_tiled` builds `core_tiled_tb.v` for the tiled and controller runs in `regression_test.sh`. `core_batch_tb.v` is the NLP batch testbench, built by `sim/test/run_nlp_batch.py`, so it is not in either filelist.

Synthesis, from anywhere on UCSD LinuxCloud: `Part3_Alphas/alpha_integrated/hardware/synth/synthesis_integrated.sh` (dense, to `dense_reports/`) or `SPARSE_NM=1 ROW=16 CTRL_OPT=511 Part3_Alphas/alpha_integrated/hardware/synth/synthesis_integrated.sh` (2:4, to `sparse_reports/`).
