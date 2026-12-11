# alpha_cg/hardware

Set up like `Part1_Vanilla/hardware`:

```
hardware/
├── verilog/      every design file + core_tb.v
└── sim/
    ├── filelist
    ├── regression_test.sh
    ├── sys_data/     input.txt, weight.txt, psum.txt
    └── test/         clock-gating monitors and scripts
```

It works on its own, without files from other parts. TAs run:

```
cd Part3_Alphas/alpha_cg/hardware/sim
iveri filelist
irun
```

`core_tb.v` opens its data files with paths relative to `sim/`, so the simulation must run from there.

`sim/test/` has the clock-gating monitors: `cg_duty_mon.v` with `run_cg_duty.sh` (duty cycle of each gated clock) and `cg_trace_mon.v` with `run_cg_equiv.sh` (cycle-by-cycle comparison with the vanilla design).
