# alpha_ctrl/hardware

Set up like `Part1_Vanilla/hardware`:

```
hardware/
├── verilog/      every design file + core_tb.v
├── sim/
│   ├── filelist
│   ├── regression_test.sh
│   └── sys_data/     input.txt, weight.txt, psum.txt
└── synth/        the Quartus setup for the row=16 2:4 build
```

It works on its own, without files from other parts. TAs run:

```
cd Part3_Alphas/alpha_ctrl/hardware/sim
iveri filelist
irun
```

`core_tb.v` opens its data files with paths relative to `sim/`, so the simulation must run from there.

`filelist` builds `core_tb.v` on the base layer. `filelist_tiled` builds `core_tiled_tb.v`, which runs tiled layers with the tile loops in the testbench or, with `-DUSE_CTRL`, in the on-chip FSM; `regression_test.sh` uses it (modes: dense, nm, tiled, ctrl, nm16, opt, full). `core_batch_tb.v` is the NLP batch testbench, built by `sim/test/run_nlp_batch.py`, so it is not in either filelist.
