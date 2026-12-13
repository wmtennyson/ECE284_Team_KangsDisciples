"""
alpha_nlp: hardware-in-the-loop accuracy with every array layer's result taken from the RTL.

1. Load SentimentNet_quant_full (final_trained_model/) and the SST-2 dev sentences.
2. Run each sentence; every layer found in nlp_hw/full_row8/<layer>/ gets its psums from
   sent_XXXX/hw_out.txt (the batch testbench output) instead of PyTorch.
3. Chain check: each layer's x_int, rebuilt from the hardware outputs of the earlier layers,
   must equal the input.txt that was simulated (and w_int the weights), so the chain is exact.
4. Print hardware-in-the-loop vs PyTorch predictions and accuracy, and the cycles per layer.

--attn adds the attention matmuls (qk0..3, pv0..3; see nlp_attn.py). --psum uses psum.txt
(the expected result) instead of hw_out.txt, to test this script before the hardware runs.
Usage: python3 nlp_full_feedback.py [--attn] [--psum] [--opt 255] [--n 872]
"""
import argparse
import os
import sys

import numpy as np
import torch

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from models.nlp_quant import SentimentNet_quant_full_64, NLP_LAYERS  # noqa: E402
from nlp_export import read_psum_file                                 # noqa: E402
from nlp_full_build import tokenize, load_split, MAX_LEN              # noqa: E402

COL = 8
HW = os.path.join(HERE, 'nlp_hw', 'full_row8')


def read_bits(path, width, signed):
    """Lines of `width`-bit fields (msb field first) -> int array [lines, fields], field 0 = lsb."""
    with open(path) as f:
        lines = [ln.strip() for ln in f if ln.strip() and not ln.startswith('#')]
    n = len(lines[0]) // width
    v = np.array([[int(ln[(n - 1 - c) * width:(n - c) * width], 2) for c in range(n)] for ln in lines])
    return np.where(v >= 1 << (width - 1), v - (1 << width), v) if signed else v


def read_input(path, ic, signed, row=8):
    """input.txt -> x_int [T, ic]."""
    v = read_bits(path, 4, signed)
    n_it = ic // row
    T = len(v) // n_it
    return np.concatenate([v[it * T:(it + 1) * T] for it in range(n_it)], axis=1)


def read_weight(path, oc, ic, row=8):
    """weight.txt (dense) -> w_int [oc, ic]."""
    v = read_bits(path, 4, signed=True)
    w = np.zeros((oc, ic), dtype=np.int64)
    n_it = ic // row
    for ot in range(oc // COL):
        for it in range(n_it):
            for c in range(COL):
                w[ot * COL + c, it * row:(it + 1) * row] = v[(ot * n_it + it) * COL + c]
    return w


class HwRunner:
    """Layer runner: hardware psums for every layer folder that exists, chain checks on the inputs."""

    def __init__(self, layers, result, signed_of):
        self.layers, self.result, self.signed_of = layers, result, signed_of
        self.s, self.bad = 0, {n: 0 for n in layers}
        self.wcache = {}

    def __call__(self, name, x_int, w_int):
        if name not in self.layers:
            return x_int @ w_int.t()
        d = os.path.join(HW, name, f'sent_{self.s:04d}')
        lead, ic, oc = x_int.shape[:-1], x_int.shape[-1], w_int.shape[0]
        x = x_int.reshape(-1, ic).numpy().astype(np.int64)
        T = x.shape[0]
        ok = np.array_equal(read_input(os.path.join(d, 'input.txt'), ic, self.signed_of[name]), x)
        wf = os.path.join(d, 'weight.txt')
        if os.path.exists(wf):                                # per-sentence weights (attention)
            ok &= np.array_equal(read_weight(wf, oc, ic), w_int.numpy().astype(np.int64))
        elif name not in self.wcache:
            self.wcache[name] = np.array_equal(read_weight(os.path.join(HW, name, 'weight.txt'), oc, ic),
                                               w_int.numpy().astype(np.int64))
            ok &= self.wcache[name]
        self.bad[name] += not ok
        f = os.path.join(d, self.result)
        p = read_psum_file(f, T, oc=oc)                       # [oc, T]
        return torch.tensor(p.T, dtype=torch.float32).reshape(*lead, oc)


def cycles(layers, opt):
    tot, toks, rows = 0, None, []
    for n in layers:
        f = os.path.join(HW, n, f'hw_run_opt{opt}.csv' if opt else 'hw_run.csv')
        if not os.path.exists(f):
            rows.append((n, None, None, None))
            continue
        r = np.loadtxt(f, delimiter=',', skiprows=1, dtype=np.int64, ndmin=2)
        c, e = int(r[:, 2].sum()), int(r[:, 3].sum())
        wl = int(r[:, 4].sum()) if r.shape[1] > 4 else 0
        toks = int(r[:, 1].sum())
        tot += c
        rows.append((n, c, e, wl))
    return rows, tot, toks


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--attn', action='store_true', help='attention matmuls on hardware too (nlp_attn.py)')
    ap.add_argument('--psum', action='store_true', help='use psum.txt instead of hw_out.txt')
    ap.add_argument('--opt', type=int, default=255, help='CTRL_OPT of the hardware run (for the cycle table)')
    ap.add_argument('--n', type=int, default=872)
    a = ap.parse_args()
    torch.set_num_threads(1)

    ck = torch.load(os.path.join(HERE, 'final_trained_model', 'SentimentNet_quant_full_model.pth'),
                    map_location='cpu', weights_only=False)
    stoi = {w: i for i, w in enumerate(ck['vocab'])}
    if a.attn:
        global HW
        from nlp_attn import AttnModel, ATTN_LAYERS, OUT_DIR
        HW = OUT_DIR
        model = AttnModel.load(ck)
        layers = NLP_LAYERS + ATTN_LAYERS
        meta0 = np.load(os.path.join(HW, 'qk0', 'meta.npz'))
    else:
        model = SentimentNet_quant_full_64(len(ck['vocab']), max_len=MAX_LEN)
        model.load_state_dict(ck['state_dict'])
        layers = NLP_LAYERS
        meta0 = np.load(os.path.join(HW, 'q', 'meta.npz'))
    model.eval()
    layers = [n for n in layers if os.path.isdir(os.path.join(HW, n))]
    signed_of = {n: bool(np.load(os.path.join(HW, n, 'meta.npz'))['signed']) for n in layers}
    sents, labels = load_split('dev')
    n = min(a.n, len(meta0['lens']))

    run = HwRunner(layers, 'psum.txt' if a.psum else 'hw_out.txt', signed_of)
    hw_preds = []
    for s in range(n):
        ids = [stoi.get(w, 1) for w in tokenize(sents[s])][:MAX_LEN] or [1]
        assert len(ids) == meta0['lens'][s] and labels[s] == meta0['labels'][s], f'sentence {s} differs from export'
        run.s = s
        with torch.no_grad():
            hw_preds.append(model(torch.tensor([ids]), run=run).argmax(1).item())
    hw_preds, tp, y = np.array(hw_preds), meta0['torch_preds'][:n], np.array(labels[:n])

    print(f'layers from {"psum.txt (expected)" if a.psum else "hardware (hw_out.txt)"}: {", ".join(layers)}')
    print(f'chain check (input rebuilt from earlier hardware outputs == simulated input.txt, weights match): '
          f'{"all OK" if not any(run.bad.values()) else run.bad}')
    print(f'predictions hardware-in-the-loop == PyTorch: {(hw_preds == tp).sum()}/{n}')
    print(f'accuracy: hardware-in-the-loop {100 * (hw_preds == y).mean():.2f}%   PyTorch {100 * (tp == y).mean():.2f}%')
    rows, tot, toks = cycles(layers, a.opt)
    print(f'cycles (CTRL_OPT={a.opt}, from hw_run csv):')
    for nm, c, e, wl in rows:
        print(f'  {nm:4s} ' + ('no run yet' if c is None else
              f'{c:9d} cycles  {c / toks:7.1f} /token  mismatches {e}' + (f'  weight lines {wl}' if wl else '')))
    if toks:
        print(f'  total {tot} cycles, {tot / toks:.1f} per token ({toks} tokens)')
    ok = not any(run.bad.values()) and (hw_preds == tp).all() and all(r[2] == 0 for r in rows if r[1] is not None)
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main()
