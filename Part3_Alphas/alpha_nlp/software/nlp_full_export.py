"""
alpha_nlp: export all six 64x64 layers of SentimentNet_quant_full for the hardware.

1. Load final_trained_model/SentimentNet_quant_full_model.pth (from nlp_full_build.py).
2. Run each dev sentence (no padding) with a runner that records every layer's x_int, w_int, psum_int.
3. Write one folder per layer, nlp_hw/full_row8/<layer>/, in the ff2 export format (nlp_export.py):
   weight.txt, meta.npz, sent_XXXX/{input,psum,plusargs}.txt. Q/K/V/O/ff1: +SIGNED=1 +NORELU=1.
4. meta.npz also holds the full model's PyTorch predictions, for the feed-back check.

Inputs of later layers come from the PyTorch integer pipeline; nlp_full_feedback.py checks they
equal the ones rebuilt from the hardware outputs of the earlier layers.
Usage: python3 nlp_full_export.py [--n 872]
"""
import argparse
import os
import sys

import numpy as np
import torch

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from models.nlp_quant import SentimentNet_quant_full_64, NLP_LAYERS  # noqa: E402
from nlp_export import write_sentence, write_weight, check_layer      # noqa: E402
from nlp_full_build import tokenize, load_split, MAX_LEN              # noqa: E402

ROW = 8
OUT_DIR = os.path.join(HERE, 'nlp_hw', 'full_row8')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--n', type=int, default=872, help='number of dev sentences')
    a = ap.parse_args()

    ck = torch.load(os.path.join(HERE, 'final_trained_model', 'SentimentNet_quant_full_model.pth'),
                    map_location='cpu', weights_only=False)
    stoi = {w: i for i, w in enumerate(ck['vocab'])}
    model = SentimentNet_quant_full_64(len(ck['vocab']), max_len=MAX_LEN)
    model.load_state_dict(ck['state_dict'])
    model.eval()
    sents, labels = load_split('dev')

    for n in NLP_LAYERS:
        lin = getattr(model, n)
        os.makedirs(os.path.join(OUT_DIR, n), exist_ok=True)
        write_weight(os.path.join(OUT_DIR, n, 'weight.txt'), lin.w_int, row=ROW, name=n)

    lens, preds = [], []
    for s in range(a.n):
        ids = [stoi.get(w, 1) for w in tokenize(sents[s])][:MAX_LEN] or [1]
        rec = {}

        def recording_run(name, x_int, w_int):
            p = x_int @ w_int.t()
            rec[name] = (x_int[0].t(), p[0].t())                   # [64, T] each
            return p

        with torch.no_grad():
            preds.append(model(torch.tensor([ids]), run=recording_run).argmax(1).item())
        for n in NLP_LAYERS:
            lin = getattr(model, n)
            x_int, psum = (t.numpy() for t in rec[n])
            check_layer(x_int, lin.w_int.numpy(), psum, signed=lin.signed)
            write_sentence(os.path.join(OUT_DIR, n, f'sent_{s:04d}'), x_int, psum, row=ROW,
                           signed=lin.signed, relu=lin.relu_hw, name=n)
        lens.append(len(ids))
        if s % 100 == 0:
            print(f'  sentence {s}/{a.n}', flush=True)

    for n in NLP_LAYERS:
        lin = getattr(model, n)
        np.savez(os.path.join(OUT_DIR, n, 'meta.npz'), lens=np.array(lens), labels=np.array(labels[:a.n]),
                 torch_preds=np.array(preds), x_delta=lin.x_delta.item(), w_delta=lin.w_delta.item(),
                 row=ROW, nm=False, signed=lin.signed, relu=lin.relu_hw, layer=n)
    acc = 100 * np.mean(np.array(preds) == np.array(labels[:a.n]))
    print(f'{os.path.relpath(OUT_DIR, HERE)}: {len(NLP_LAYERS)} layers x {a.n} sentences, {sum(lens)} tokens, '
          f'PyTorch accuracy on them {acc:.2f}%')


if __name__ == '__main__':
    main()
