"""
alpha_nlp: build the all-layers 4-bit model (SentimentNet_quant_full) from a trained checkpoint.

1. Load the trained SentimentNet_quant (ff2 already 4-bit) and copy it into SentimentNet_quant_full.
2. Calibrate the input range of Q, K, V, O, ff1 (percentile of |x| on 4000 training sentences).
3. Check every layer fits the array (x, w 4-bit, |psum| < 2^15) on all 872 dev sentences.
4. Compare with the original model: accuracy and how many predictions change.
5. Save final_trained_model/SentimentNet_quant_full[_nm24]_model.pth.

No training, runs on CPU in about a minute. Needs data/SST-2.zip (as nlp_feedback.py).
Usage: python3 nlp_full_build.py [--nm] [--pct 99.9]
"""
import argparse
import csv
import io
import os
import re
import sys
import zipfile

import numpy as np
import torch

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from models.nlp_quant import SentimentNet_quant_64, SentimentNet_quant_full_64, NLP_LAYERS  # noqa: E402

MAX_LEN = 64
CKPT = {False: 'SentimentNet_quant_64_model.pth', True: 'SentimentNet_quant_64_nm24_model.pth'}
OUT = {False: 'SentimentNet_quant_full_model.pth', True: 'SentimentNet_quant_full_nm24_model.pth'}


def tokenize(s):                       # identical to the notebook
    return re.findall(r"[a-z0-9']+|[^\sa-z0-9']", s.lower())


def load_split(split):
    with zipfile.ZipFile(os.path.join(HERE, 'data', 'SST-2.zip')) as z:
        text = z.read(f'SST-2/{split}.tsv').decode('utf-8')
    rows = list(csv.DictReader(io.StringIO(text), delimiter='\t', quoting=csv.QUOTE_NONE))
    return [r['sentence'] for r in rows], [int(r['label']) for r in rows]


def batches(ids, bs=128):
    for i in range(0, len(ids), bs):
        chunk = ids[i:i + bs]
        t = torch.zeros(len(chunk), max(map(len, chunk)), dtype=torch.long)
        for j, x in enumerate(chunk):
            t[j, :len(x)] = torch.tensor(x)
        yield t


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--nm', action='store_true', help='start from the 2:4 ff2 checkpoint')
    ap.add_argument('--pct', type=float, default=99.9)
    a = ap.parse_args()
    torch.manual_seed(0)

    ck = torch.load(os.path.join(HERE, 'final_trained_model', CKPT[a.nm]), map_location='cpu', weights_only=False)
    vocab = ck['vocab']
    stoi = {w: i for i, w in enumerate(vocab)}
    encode = lambda s: [stoi.get(w, 1) for w in tokenize(s)][:MAX_LEN] or [1]
    base = SentimentNet_quant_64(len(vocab), max_len=MAX_LEN)
    base.load_state_dict(ck['state_dict'])
    base.eval()

    # 1-2
    model = SentimentNet_quant_full_64(len(vocab), max_len=MAX_LEN)
    model.load_base(base)
    model.eval()
    tr_s, _ = load_split('train')
    pick = np.random.default_rng(0).choice(len(tr_s), 4000, replace=False)
    model.calibrate(batches([encode(tr_s[i]) for i in pick]), pct=a.pct)

    # 3-4
    dev_s, dev_y = load_split('dev')
    dev_ids = [encode(s) for s in dev_s]
    stats = {n: [0, 0, 0] for n in NLP_LAYERS}          # min x, max x, max |psum|

    def checking_run(name, x_int, w_int):
        p = x_int @ w_int.t()
        st = stats[name]
        st[0], st[1] = min(st[0], int(x_int.min())), max(st[1], int(x_int.max()))
        st[2] = max(st[2], int(p.abs().max()))
        return p

    with torch.no_grad():
        p_full = torch.cat([model(t, run=checking_run).argmax(1) for t in batches(dev_ids)]).numpy()
        p_base = torch.cat([base(t).argmax(1) for t in batches(dev_ids)]).numpy()
    y = np.array(dev_y)
    for n in NLP_LAYERS:
        lin = getattr(model, n)
        w = lin.w_int
        print(f'  {n:3s} x_alpha {lin.x_alpha.item():.3f}  x_int {stats[n][0]}..{stats[n][1]}  '
              f'w_int {int(w.min())}..{int(w.max())}  max |psum| {stats[n][2]}')
        lo, hi = (-8, 7) if lin.signed else (0, 15)
        assert lo <= stats[n][0] and stats[n][1] <= hi and -8 <= w.min() and w.max() <= 7
        assert stats[n][2] < 2 ** 15, f'{n}: psum overflows 16-bit'
    flip = p_full != p_base
    print(f'dev accuracy: all six layers 4-bit {100 * (p_full == y).mean():.2f}%   '
          f'original (ff2 only) {100 * (p_base == y).mean():.2f}%')
    print(f'  predictions changed: {flip.sum()} of {len(y)} '
          f'(right->wrong {(flip & (p_base == y)).sum()}, wrong->right {(flip & (p_full == y)).sum()})')

    # 5
    path = os.path.join(HERE, 'final_trained_model', OUT[a.nm])
    torch.save({'state_dict': model.state_dict(), 'vocab': vocab, 'pct': a.pct, 'base': CKPT[a.nm],
                'accuracy': 100 * (p_full == y).mean()}, path)
    print('saved', os.path.relpath(path, HERE))


if __name__ == '__main__':
    main()
