"""
Shared realistic workload for the power comparison, the NLP ff2 layer (64x64, K=1) with the
2:4-pruned weights of SentimentNet_quant_64_nm24, on a fixed set of SST-2 validation sentences,
exported in every format the builds need. Same sentences, same model, same activations everywhere.

  nlp_hw/wl_dense_row8/   dense format (pruned zeros stored), row=8: baseline, alpha_cg,
                          alpha_nm dense, alpha_ctrl dense
  nlp_hw/wl_nm_row8/      2:4 compressed, row=8:  alpha_nm 4x8 (SPARSE_NM=1, row=8)
  nlp_hw/wl_nm_row16/     2:4 compressed, row=16: alpha_nm / alpha_ctrl 8x8 (SPARSE_NM=1, row=16)

Self-check: the row=16 export is compared byte for byte with the existing nlp_hw/nm24_row16/
(exported from the notebook), which proves this CPU setup reproduces the notebook's integers.
"""
import argparse
import filecmp
import os
import sys

import numpy as np
import torch

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from models.nlp_quant import SentimentNet_quant_64
from models.quant_layer import act_quantization  
from nlp_export import write_sentence, write_weight, check_layer, check_nm 
from nlp_feedback import tokenize, load_dev, MAX_LEN 

CKPT = 'final_trained_model/SentimentNet_quant_64_nm24_model.pth'
FORMATS = {  # (row, nm)
    'wl_dense_row8': (8, False),
    'wl_nm_row8':    (8, True),
    'wl_nm_row16':   (16, True),
}


def layer_ints(model, tokens):
    """Same as layer_ints() in NLP_Quant_Training.ipynb."""
    with torch.no_grad():
        h, ff2_in, mask = model.pre(tokens)
        x_delta = (model.ff2.act_alpha / 15).item()
        w_delta = (model.ff2.weight_quant.wgt_alpha / 7).item()
        x_q = act_quantization(4)(ff2_in, model.ff2.act_alpha)
        x_int = (x_q / x_delta).round()[0, :, 0, :]
        weight_q = model.ff2.weight_quant(model.ff2.weight) * model.ff2.nm_mask
        w_int = (weight_q / w_delta).round()[:, :, 0, 0]
    return x_int, w_int, x_delta, w_delta


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--n', type=int, default=32, help='first N validation sentences (default 32)')
    args = ap.parse_args()
    torch.set_num_threads(1)

    sentences, labels = load_dev(os.path.join(HERE, 'data', 'SST-2.zip'))
    ckpt = torch.load(os.path.join(HERE, CKPT), map_location='cpu', weights_only=False)
    stoi = {w: i for i, w in enumerate(ckpt['vocab'])}
    model = SentimentNet_quant_64(len(ckpt['vocab']), max_len=MAX_LEN)
    model.load_state_dict(ckpt['state_dict'])
    model.eval()

    lens, labs, preds = [], [], []
    for s in range(args.n):
        ids = [stoi.get(w, 1) for w in tokenize(sentences[s])][:MAX_LEN] or [1]
        tokens = torch.tensor([ids])
        x_int, w_int, x_delta, w_delta = layer_ints(model, tokens)
        psum_int = w_int @ x_int
        check_layer(x_int.numpy(), w_int.numpy(), psum_int.numpy())
        if s == 0:
            assert check_nm(w_int.numpy().astype(int)), 'ff2 weights are not 2:4'
        for folder, (row, nm) in FORMATS.items():
            out = os.path.join(HERE, 'nlp_hw', folder)
            os.makedirs(out, exist_ok=True)
            if s == 0:
                write_weight(f'{out}/weight.txt', w_int, row=row, nm=nm)
            write_sentence(f'{out}/sent_{s:04d}', x_int, psum_int, row=row)
        with torch.no_grad():
            preds.append(model(tokens).argmax(1).item())
        lens.append(len(ids))
        labs.append(labels[s])

    for folder, (row, nm) in FORMATS.items():
        np.savez(os.path.join(HERE, 'nlp_hw', folder, 'meta.npz'), lens=np.array(lens),
                 labels=np.array(labs), torch_preds=np.array(preds), x_delta=x_delta,
                 w_delta=w_delta, row=row, nm=nm)

    # self-check against the notebook's row=16 export
    ref = os.path.join(HERE, 'nlp_hw', 'nm24_row16')
    new = os.path.join(HERE, 'nlp_hw', 'wl_nm_row16')
    files = ['weight.txt'] + [f'sent_{s:04d}/{f}' for s in range(args.n)
                              for f in ('input.txt', 'psum.txt', 'plusargs.txt')]
    bad = [f for f in files if not filecmp.cmp(f'{ref}/{f}', f'{new}/{f}', shallow=False)]
    ref_meta = np.load(f'{ref}/meta.npz')
    assert (ref_meta['torch_preds'][:args.n] == np.array(preds)).all(), 'PyTorch predictions differ'
    if bad:
        sys.exit(f'MISMATCH with nlp_hw/nm24_row16: {bad[:5]} ...')
    print(f'{args.n} sentences, {sum(lens)} tokens ({sum(lens) / args.n:.1f}/sentence), '
          f'PyTorch accuracy on them {100 * np.mean(np.array(preds) == np.array(labs)):.2f}%')
    print('row=16 export identical to nlp_hw/nm24_row16 (notebook) -> integers reproduced exactly')
    for folder in FORMATS:
        print(f'  wrote nlp_hw/{folder}/')


if __name__ == '__main__':
    main()
