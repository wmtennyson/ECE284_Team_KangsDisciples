"""
Tiny 4-bit sentiment classifier for the alpha_ctrl NLP mapping.

One transformer-style encoder block; the second feed-forward layer `ff2` is the layer mapped
onto the 8x8 systolic array:

  tokens -> embedding + position -> self-attention (float) -> +res, LayerNorm
         -> ff1: 1x1 conv 64->64 (float, bias) -> ReLU
         -> ff2: QuantConv2d 1x1 64->64, 4-bit act / 4-bit weight, NO bias   <- hardware
         -> ReLU                                                              <- hardware SFU
         -> +res, LayerNorm -> masked mean over tokens -> Linear(64 -> 2)

2:4 sparsity: ff2 is a QuantConv2dNM. Its mask is all ones (= plain QuantConv2d) until
set_nm_mask() is called; after that the mask is applied to the *quantized* weights, so pruned
weights are exactly 0 (quant_layer normalizes weights by mean/std before quantizing, so masking
the float weights would not give zeros).
"""
import torch
import torch.nn as nn
import torch.nn.functional as F
from models.quant_layer import QuantConv2d


class QuantConv2dNM(QuantConv2d):
    """QuantConv2d with an optional N:M mask along input channels (groups of M consecutive channels)."""

    def __init__(self, in_channels, out_channels, kernel_size, n=2, m=4, **kwargs):
        super().__init__(in_channels, out_channels, kernel_size, **kwargs)
        assert in_channels % m == 0
        self.n, self.m = n, m
        self.register_buffer('nm_mask', torch.ones(out_channels, in_channels, kernel_size, kernel_size))

    @torch.no_grad()
    def set_nm_mask(self):
        """Keep the N largest-magnitude (normalized) weights in every group of M input channels."""
        w = self.weight.data
        w = (w - w.mean()) / w.std()                              # same normalization as weight_quantize_fn
        o, i, kh, kw = w.shape
        g = w.abs().permute(0, 2, 3, 1).reshape(o, kh, kw, i // self.m, self.m)
        keep = g.topk(self.n, dim=-1).indices
        mask = torch.zeros_like(g).scatter_(-1, keep, 1.0)
        self.nm_mask.copy_(mask.reshape(o, kh, kw, i).permute(0, 3, 1, 2))

    def forward(self, x):
        weight_q = self.weight_quant(self.weight) * self.nm_mask
        self.weight_q = torch.nn.Parameter(weight_q)              # same bookkeeping as QuantConv2d
        x = self.act_alq(x, self.act_alpha)
        return F.conv2d(x, weight_q, self.bias, self.stride, self.padding, self.dilation, self.groups)


class SentimentNet_quant(nn.Module):
    def __init__(self, vocab_size, d=64, max_len=64, n_heads=4, n_classes=2, dropout=0.1):
        super().__init__()
        self.max_len = max_len
        self.embed = nn.Embedding(vocab_size, d, padding_idx=0)
        self.pos = nn.Embedding(max_len, d)
        self.attn = nn.MultiheadAttention(d, n_heads, dropout=dropout, batch_first=True)
        self.ln1 = nn.LayerNorm(d)
        self.ff1 = nn.Conv2d(d, d, kernel_size=1) 
        self.relu1 = nn.ReLU()
        self.ff2 = QuantConv2dNM(d, d, kernel_size=1) # hardware layer (bias=False)
        self.relu2 = nn.ReLU()                        # hardware SFU ReLU
        self.ln2 = nn.LayerNorm(d)
        self.drop = nn.Dropout(dropout)
        self.classifier = nn.Linear(d, n_classes)

    def pre(self, tokens):
        """tokens [B, T] (0 = pad) -> (h [B, T, d], ff2 input [B, d, 1, T], mask [B, T])."""
        mask = tokens != 0
        pos = torch.arange(tokens.size(1), device=tokens.device)
        x = self.drop(self.embed(tokens) + self.pos(pos))
        a, _ = self.attn(x, x, x, key_padding_mask=~mask, need_weights=False)
        h = self.ln1(x + self.drop(a))
        ff2_in = self.relu1(self.ff1(h.transpose(1, 2).unsqueeze(2)))
        return h, ff2_in, mask

    def post(self, h, ff2_out, mask):
        """ff2_out = ReLU(ff2(ff2_in)) [B, d, 1, T] -> logits [B, n_classes]."""
        y = ff2_out.squeeze(2).transpose(1, 2)
        h = self.ln2(h + self.drop(y))
        m = mask.unsqueeze(-1).float()
        pooled = (h * m).sum(1) / m.sum(1).clamp(min=1.0)
        return self.classifier(pooled)

    def forward(self, tokens):
        h, ff2_in, mask = self.pre(tokens)
        return self.post(h, self.relu2(self.ff2(ff2_in)), mask)

    def show_params(self):
        self.ff2.show_params()


def SentimentNet_quant_64(vocab_size, **kwargs):
    return SentimentNet_quant(vocab_size, d=64, **kwargs)


# ---------------------------------------------------------------------------------------------
# alpha_nlp: all six 64x64 layers (Q, K, V, O, ff1, ff2) as 4-bit integer layers for the array.
#
# Built from a trained SentimentNet_quant by post-training quantization (no retraining):
#   weights  int -7..7 per tensor (ff2 keeps its trained quantizer), x_int signed -8..7
#   (unsigned 0..15 for ff2), act alpha = a percentile of |x| on calibration data.
# Each layer is psum_int = x_int @ w_int^T on the array (16-bit, no bias), then in Python
# y = psum_int * x_delta * w_delta + bias. Only ff2 keeps its ReLU on hardware; ff1's ReLU
# comes after its (Python) bias. Inference only.
#
# forward(tokens, run=...) : `run(name, x_int, w_int) -> psum_int` computes each layer, the
# default in PyTorch; export wraps it to record the layer, feedback swaps in hardware psums.
# ---------------------------------------------------------------------------------------------
NLP_LAYERS = ['q', 'k', 'v', 'o', 'ff1', 'ff2']     # q, k, v share one input


class IntLinear(nn.Module):
    """4-bit integer linear layer: fixed w_int, scales and float bias (buffers only)."""

    def __init__(self, d_in, d_out, signed=True, relu_hw=False):
        super().__init__()
        self.signed, self.relu_hw = signed, relu_hw
        self.register_buffer('w_int', torch.zeros(d_out, d_in))
        self.register_buffer('w_delta', torch.tensor(1.0))
        self.register_buffer('x_alpha', torch.tensor(1.0))
        self.register_buffer('bias', torch.zeros(d_out))

    @property
    def x_delta(self):
        return self.x_alpha / (7 if self.signed else 15)

    def quant_x(self, x):
        """float [..., d_in] -> integer-valued float tensor: -8..7 (signed) or 0..15."""
        lo, hi = (-8, 7) if self.signed else (0, 15)
        return torch.clamp(torch.round(x / self.x_delta), lo, hi)

    def dequant(self, psum_int):
        y = psum_int * (self.x_delta * self.w_delta) + self.bias
        return torch.relu(y) if self.relu_hw else y

    def set_weight(self, w, bias=None):
        """Symmetric per-tensor -7..7, step chosen to minimize the weight MSE."""
        best = None
        for f in torch.linspace(0.3, 1.0, 36):
            dl = f * w.abs().max() / 7
            e = ((torch.clamp(torch.round(w / dl), -7, 7) * dl - w) ** 2).sum()
            if best is None or e < best[0]:
                best = (e, dl)
        self.w_delta.fill_(best[1])
        self.w_int.copy_(torch.clamp(torch.round(w / best[1]), -7, 7))
        if bias is not None:
            self.bias.copy_(bias)


def torch_run(name, x_int, w_int):
    """Default layer runner: the integer matmul the array computes."""
    return x_int @ w_int.t()


class SentimentNet_quant_full(nn.Module):
    def __init__(self, vocab_size, d=64, max_len=64, n_heads=4, n_classes=2):
        super().__init__()
        self.d, self.n_heads = d, n_heads
        self.embed = nn.Embedding(vocab_size, d, padding_idx=0)
        self.pos = nn.Embedding(max_len, d)
        self.ln1, self.ln2 = nn.LayerNorm(d), nn.LayerNorm(d)
        self.classifier = nn.Linear(d, n_classes)
        self.q, self.k, self.v, self.o, self.ff1 = (IntLinear(d, d) for _ in range(5))
        self.ff2 = IntLinear(d, d, signed=False, relu_hw=True)

    @torch.no_grad()
    def load_base(self, base):
        """Copy a trained SentimentNet_quant: float layers as they are, ff2's trained 4-bit ints."""
        d = self.d
        for n in ['embed', 'pos', 'ln1', 'ln2', 'classifier']:
            getattr(self, n).load_state_dict(getattr(base, n).state_dict())
        wi, bi = base.attn.in_proj_weight, base.attn.in_proj_bias
        for j, n in enumerate(['q', 'k', 'v']):
            getattr(self, n).set_weight(wi[j*d:(j+1)*d], bi[j*d:(j+1)*d])
        self.o.set_weight(base.attn.out_proj.weight, base.attn.out_proj.bias)
        self.ff1.set_weight(base.ff1.weight[:, :, 0, 0], base.ff1.bias)
        f2 = base.ff2                                    # same ints as the ff2-only export
        self.ff2.w_delta.fill_((f2.weight_quant.wgt_alpha / 7).item())
        self.ff2.w_int.copy_(torch.round(f2.weight_quant(f2.weight) * f2.nm_mask / self.ff2.w_delta)[:, :, 0, 0])
        self.ff2.x_alpha.fill_(f2.act_alpha.item())

    def layer(self, name, x, run):
        lin = getattr(self, name)
        return lin.dequant(run(name, lin.quant_x(x), lin.w_int))

    def forward(self, tokens, run=torch_run, collect=None):
        """tokens [B, T] (0 = pad) -> logits. collect: dict, filled with each layer's float input."""
        mask = tokens != 0
        B, T = tokens.shape
        H, hd = self.n_heads, self.d // self.n_heads
        x = self.embed(tokens) + self.pos(torch.arange(T, device=tokens.device))

        def lay(name, inp):
            if collect is not None:
                collect.setdefault(name, []).append(inp[mask])
            return self.layer(name, inp, run)

        q, k, v = lay('q', x), lay('k', x), lay('v', x)
        sp = lambda t: t.view(B, T, H, hd).transpose(1, 2)
        s = (sp(q) @ sp(k).transpose(-1, -2)) / hd ** 0.5
        s = s.masked_fill(~mask[:, None, None, :], float('-inf'))
        ctx = (s.softmax(-1) @ sp(v)).transpose(1, 2).reshape(B, T, self.d)
        h = self.ln1(x + lay('o', ctx))
        f1 = torch.relu(lay('ff1', h))
        h = self.ln2(h + lay('ff2', f1))
        m = mask.unsqueeze(-1).float()
        return self.classifier((h * m).sum(1) / m.sum(1).clamp(min=1.0))

    @torch.no_grad()
    def calibrate(self, batches, pct=99.9):
        """x_alpha of every layer but ff2 = pct-th percentile of |input| over `batches` of tokens,
        collected with float (unquantized) layers."""
        vals = {}
        for tokens in batches:
            self._float_forward(tokens, vals)
        for n in ['q', 'k', 'v', 'o', 'ff1']:
            a = torch.cat(vals[n]).abs().flatten()
            idx = torch.randperm(a.numel(), generator=torch.Generator().manual_seed(0))[:2_000_000]
            getattr(self, n).x_alpha.fill_(torch.quantile(a[idx], pct / 100).item())

    def _float_forward(self, tokens, vals):
        """forward() with the five new layers unquantized (w_int*w_delta, x not rounded), to collect inputs."""
        saved = {}
        for n in ['q', 'k', 'v', 'o', 'ff1']:
            lin = getattr(self, n)
            saved[n] = lin.quant_x
            lin.quant_x = (lambda l: (lambda x: x / l.x_delta))(lin)    # no rounding / clamping
        try:
            self.forward(tokens, collect=vals)
        finally:
            for n, f in saved.items():
                del getattr(self, n).quant_x


def SentimentNet_quant_full_64(vocab_size, **kwargs):
    return SentimentNet_quant_full(vocab_size, d=64, **kwargs)
