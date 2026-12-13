# alpha_nlp/software

- [NLP_Quant_Training.ipynb](NLP_Quant_Training.ipynb): trains the classifier and maps FF2 only.
- `nlp_full_build.py`, `nlp_attn.py`, `nlp_full_feedback.py`: the full block (build the checkpoint, export to hardware, check accuracy).
- `nlp_full_export.py`: exports the six linear layers only.

To reproduce the full-block result, put the GLUE SST-2 dataset at `data/SST-2.zip` (not included), then:

```
cd Part3_Alphas/alpha_nlp/software
python3 nlp_attn.py --export --n 8
python3 ../hardware/sim/test/run_nlp_batch.py --opt 255 --n 8 nlp_hw/full_attn_row8/*
python3 nlp_full_feedback.py --attn --opt 255 --n 8
```

This runs eight sentences; leave out `--n 8` for all 872. The checkpoint is included, so `nlp_full_build.py` is optional.
