# alpha_nlp/hardware

Run everything from `sim/`. Each test prints "No error detected".

Base layer:

```
cd Part3_Alphas/alpha_nlp/hardware/sim
iveri filelist
irun
```

NLP layers, one sample sentence each:

```
iverilog -g2012 -s core_batch_tb -Pcore_batch_tb.CTRL_OPT=255 -c filelist_nlp -o compiled
vvp compiled +DIR=sys_data_nlp/ff2                                     # feed-forward layer 2
vvp compiled +DIR=sys_data_nlp/q   +SIGNED=1 +NORELU=1                 # query projection
vvp compiled +DIR=sys_data_nlp/qk0 +SIGNED=1 +NORELU=1 +PER_SENT_W=1   # attention Q·Kᵀ, head 0
vvp compiled +DIR=sys_data_nlp/pv0 +NORELU=1 +PER_SENT_W=1             # attention P·V, head 0
```

Changes from alpha_ctrl: `mac.v` can sign-extend the activation (`cfg_act_signed`) and `sfu.sv` can output the raw accumulator (`cfg_no_relu`). With both at 0 the design behaves like alpha_ctrl.
