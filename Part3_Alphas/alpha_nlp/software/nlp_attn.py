"""
alpha_nlp (C): the attention matmuls on the array as well, per head h (4 heads, 16 dims):
  qk<h>: scores = Q_h K_h^T  -- K_h is the weight matrix (OC = keys, padded to 8; IC = 16),
         Q_h streams in signed (-8..7), raw output
  pv<h>: ctx = P_h V_h       -- V_h^T is the weight matrix (OC = 16; IC = keys, padded to 8),
         P_h (softmax) streams in unsigned (0..15 = prob*15), raw output
Softmax, LayerNorm, residuals, pooling, classifier stay in Python. K, V change every sentence,
so each sentence folder has its own weight.txt + dims.txt (core_batch_tb.v +PER_SENT_W=1).

1. AttnModel: SentimentNet_quant_full + 4-bit Q/K/V/P; Q/K/V ranges calibrated (p99.9 of |x|,
   4000 train sentences, same sample as nlp_full_build.py), recomputed identically on load.
2. --export: all 14 array layers (q k v o ff1 ff2 + qk0..3 pv0..3) -> nlp_hw/full_attn_row8/.
Usage: python3 nlp_attn.py --export [--n 872]      (accuracy is printed either way)
"""
import argparse
import os
import sys

import numpy as np
import torch

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from models.nlp_quant import SentimentNet_quant_full, NLP_LAYERS, torch_run   # noqa: E402
from nlp_export import write_sentence, write_weight, check_layer               # noqa: E402
from nlp_full_build import tokenize, load_split, batches, MAX_LEN              # noqa: E402

H, HD, ROW = 4, 16, 8
ATTN_LAYERS = [f'qk{h}' for h in range(H)] + [f'pv{h}' for h in range(H)]
OUT_DIR = os.path.join(HERE, 'nlp_hw', 'full_attn_row8')
pad8 = lambda n: (n + 7) // 8 * 8


class AttnModel(SentimentNet_quant_full):
    """Inference only, one sentence at a time (no padding) in forward()."""

    def __init__(self, vocab_size):
        super().__init__(vocab_size, d=64, max_len=MAX_LEN)
        self.register_buffer('qkv_alpha', torch.ones(3))         # Q, K, V operand ranges

    @classmethod
    def load(cls, ck, pct=99.9):
        m = cls(len(ck['vocab']))
        m.load_state_dict(ck['state_dict'], strict=False)
        m.eval()
        stoi = {w: i for i, w in enumerate(ck['vocab'])}
        tr, _ = load_split('train')
        pick = np.random.default_rng(0).choice(len(tr), 4000, replace=False)
        ids = [[stoi.get(w, 1) for w in tokenize(tr[i])][:MAX_LEN] or [1] for i in pick]
        vals = [[], [], []]
        with torch.no_grad():
            for t in batches(ids):
                mask = t != 0
                x = m.embed(t) + m.pos(torch.arange(t.size(1)))
                for j, n in enumerate(['q', 'k', 'v']):
                    vals[j].append(m.layer(n, x, torch_run)[mask].abs().flatten())
        for j in range(3):
            a = torch.cat(vals[j])
            idx = torch.randperm(a.numel(), generator=torch.Generator().manual_seed(0))[:2_000_000]
            m.qkv_alpha[j] = torch.quantile(a[idx], pct / 100)
        return m

    def forward(self, tokens, run=torch_run, collect=None):
        assert tokens.size(0) == 1 and (tokens != 0).all(), 'one sentence, no padding'
        T, Tp = tokens.size(1), pad8(tokens.size(1))
        x = self.embed(tokens) + self.pos(torch.arange(T))
        q, k, v = (self.layer(n, x, run)[0] for n in ['q', 'k', 'v'])          # [T, 64] float
        dq, dk, dv = (self.qkv_alpha / 7).tolist()
        qi, ki, vi = (torch.clamp(torch.round(t / d), -8, 7) for t, d in ((q, dq), (k, dk), (v, dv)))
        ctx = torch.zeros(T, self.d)
        for h in range(H):
            sl = slice(h * HD, (h + 1) * HD)
            kw = torch.zeros(Tp, HD)
            kw[:T] = ki[:, sl]                                                 # weights: keys x dims
            s = run(f'qk{h}', qi[:, sl], kw)[:, :T] * (dq * dk / HD ** 0.5)
            p = torch.round(s.softmax(-1) * 15)                                # 0..15
            pin = torch.zeros(T, Tp)
            pin[:, :T] = p
            vw = torch.zeros(HD, Tp)
            vw[:, :T] = vi[:, sl].t()                                          # weights: dims x keys
            ctx[:, sl] = run(f'pv{h}', pin, vw) * (dv / 15)
        h1 = self.ln1(x + self.layer('o', ctx.unsqueeze(0), run))
        f1 = torch.relu(self.layer('ff1', h1, run))
        h2 = self.ln2(h1 + self.layer('ff2', f1, run))
        return self.classifier(h2.mean(1))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--export', action='store_true')
    ap.add_argument('--n', type=int, default=872)
    a = ap.parse_args()
    torch.set_num_threads(1)
    ck = torch.load(os.path.join(HERE, 'final_trained_model', 'SentimentNet_quant_full_model.pth'),
                    map_location='cpu', weights_only=False)
    model = AttnModel.load(ck)
    stoi = {w: i for i, w in enumerate(ck['vocab'])}
    sents, labels = load_split('dev')
    print('Q/K/V operand alphas:', [round(v, 3) for v in model.qkv_alpha.tolist()])

    all_layers = NLP_LAYERS + ATTN_LAYERS
    signed = {n: getattr(model, n).signed for n in NLP_LAYERS}
    signed.update({n: n.startswith('qk') for n in ATTN_LAYERS})
    relu = {n: getattr(model, n).relu_hw for n in NLP_LAYERS}
    relu.update({n: False for n in ATTN_LAYERS})
    if a.export:
        for n in NLP_LAYERS:
            os.makedirs(os.path.join(OUT_DIR, n), exist_ok=True)
            write_weight(os.path.join(OUT_DIR, n, 'weight.txt'), getattr(model, n).w_int, row=ROW, name=n)
    stats = {n: [0, 0, 0] for n in all_layers}          # min x, max x, max |psum|
    lens, preds, n_sent = [], [], min(a.n, len(sents))
    for s in range(n_sent):
        ids = [stoi.get(w, 1) for w in tokenize(sents[s])][:MAX_LEN] or [1]
        rec = {}

        def recording_run(name, x_int, w_int):
            p = x_int @ w_int.t()
            x2, p2 = x_int.reshape(-1, x_int.shape[-1]), p.reshape(-1, p.shape[-1])
            rec[name] = (x2.t().numpy(), w_int.numpy(), p2.t().numpy())     # [IC,T], [OC,IC], [OC,T]
            st = stats[name]
            st[0], st[1], st[2] = min(st[0], int(x2.min())), max(st[1], int(x2.max())), max(st[2], int(p.abs().max()))
            return p

        with torch.no_grad():
            preds.append(model(torch.tensor([ids]), run=recording_run).argmax(1).item())
        lens.append(len(ids))
        if a.export:
            for n in all_layers:
                x, w, p = rec[n]
                check_layer(x, w, p, signed=signed[n])
                d = os.path.join(OUT_DIR, n, f'sent_{s:04d}')
                write_sentence(d, x, p, row=ROW, signed=signed[n], relu=relu[n], name=n)
                if n in ATTN_LAYERS:
                    write_weight(os.path.join(d, 'weight.txt'), w, row=ROW, name=n)
                    with open(os.path.join(d, 'dims.txt'), 'w') as f:
                        f.write(f'{w.shape[1]} {w.shape[0]}\n')
            if s % 100 == 0:
                print(f'  sentence {s}/{n_sent}', flush=True)
    y = np.array(labels[:n_sent])
    preds = np.array(preds)
    for n in all_layers:
        print(f'  {n:4s} x_int {stats[n][0]}..{stats[n][1]}  max |psum| {stats[n][2]}')
        assert stats[n][2] < 2 ** 15
    print(f'accuracy, all 14 array layers 4-bit (PyTorch integer pipeline): {100 * (preds == y).mean():.2f}%')
    if a.export:
        for n in all_layers:
            lin = getattr(model, n, None)
            np.savez(os.path.join(OUT_DIR, n, 'meta.npz'), lens=np.array(lens), labels=y, torch_preds=preds,
                     x_delta=lin.x_delta.item() if lin is not None else 1.0,
                     w_delta=lin.w_delta.item() if lin is not None else 1.0,
                     row=ROW, nm=False, signed=signed[n], relu=relu[n], per_sent_w=n in ATTN_LAYERS, layer=n,
                     qkv_alpha=model.qkv_alpha.numpy())
        print(f'{os.path.relpath(OUT_DIR, HERE)}: {len(all_layers)} layers x {n_sent} sentences')


if __name__ == '__main__':
    main()
