# 1. Read frames X0..X3 ([8,16,16] CHW, unsigned 8-bit) and the trained 4-bit weights W (w_int.npy, OIHW).
# 2. Zero-pad to 18x18 (3x3 conv, padding 1), split X0 into high/low nibbles, dXi = sat4(Xi - X0) (host side).
# 3. Write stimulus: weight_kij0..8.txt, x0_high.txt, x0_low.txt, dx1..3.txt (one line per padded pixel).
# 4. Golden: Y0 = 16*(W*X0_high) + W*X0_low, Yi = Y0 + W*dXi; raw psums, no ReLU -> y0..y3.txt.
# 5. Analysis: Yi error vs W*Xi with full 8-bit Xi (max err, MSE, SQNR), dX saturation, pass counts.
import os
import numpy as np

D = os.path.dirname(os.path.abspath(__file__))
C, H, Wd, K, PAD = 8, 16, 16, 3, 1
HP, WP = H + 2 * PAD, Wd + 2 * PAD   # 18x18 padded input
OH, OW = HP - K + 1, WP - K + 1      # 16x16 output
YBW = 32                             # bits per output lane in y*.txt

X = [np.loadtxt(f'{D}/X{i}.txt', dtype=np.int64).reshape(C, H, Wd) for i in range(4)]
Wt = np.load(f'{D}/w_int.npy').astype(np.int64)   # [out, in, ky, kx]
assert Wt.shape == (C, C, K, K) and Wt.min() >= -8 and Wt.max() <= 7

pad = lambda x: np.pad(x, ((0, 0), (PAD, PAD), (PAD, PAD)))
x0p = pad(X[0])
x0_hi, x0_lo = x0p >> 4, x0p & 0xF
dx_raw = [pad(X[i]) - x0p for i in (1, 2, 3)]
dx = [np.clip(d, -8, 7) for d in dx_raw]

def conv(xp):                        # -> [out, OH, OW]
    y = np.zeros((C, OH, OW), dtype=np.int64)
    for ky in range(K):
        for kx in range(K):
            y += np.einsum('oi,ihw->ohw', Wt[:, :, ky, kx], xp[:, ky:ky + OH, kx:kx + OW])
    return y

def conv_kij(xp, k):                 # one kij pass, as the array computes it
    ky, kx = divmod(k, K)
    return np.einsum('oi,ihw->ohw', Wt[:, :, ky, kx], xp[:, ky:ky + OH, kx:kx + OW])

# per-pass psums must fit the 16-bit pmem
for xp in [x0_hi, x0_lo] + dx:
    assert max(np.abs(conv_kij(xp, k)).max() for k in range(K * K)) < 2**15

y0 = 16 * conv(x0_hi) + conv(x0_lo)
ys = [y0] + [y0 + conv(d) for d in dx]
assert np.array_equal(y0, conv(x0p))
assert max(np.abs(y).max() for y in ys) < 2**(YBW - 1)

hdr = lambda f, a, b: f.write(f'#{a}0{b}7[msb-lsb],...,{a}0{b}0[msb-lsb]#\n'
                              f'#{a}1{b}7[msb-lsb],...,{a}1{b}0[msb-lsb]#\n#................#\n')
bits = lambda v, n: format(int(v) & ((1 << n) - 1), f'0{n}b')

for k in range(K * K):
    ky, kx = divmod(k, K)
    with open(f'{D}/weight_kij{k}.txt', 'w') as f:
        hdr(f, 'col', 'row')
        for o in range(C):
            f.write(''.join(bits(Wt[o, i, ky, kx], 4) for i in reversed(range(C))) + '\n')

for name, xp in [('x0_high', x0_hi), ('x0_low', x0_lo), ('dx1', dx[0]), ('dx2', dx[1]), ('dx3', dx[2])]:
    with open(f'{D}/{name}.txt', 'w') as f:
        hdr(f, 'time', 'row')
        for n in range(HP * WP):
            r, c = divmod(n, WP)
            f.write(''.join(bits(xp[i, r, c], 4) for i in reversed(range(C))) + '\n')

for i, y in enumerate(ys):
    with open(f'{D}/y{i}.txt', 'w') as f:
        hdr(f, 'time', 'col')
        for n in range(OH * OW):
            r, c = divmod(n, OW)
            f.write(''.join(bits(y[o, r, c], YBW) for o in reversed(range(C))) + '\n')

print(f'max |Y| = {max(np.abs(y).max() for y in ys)} (fits int{YBW}; int16 would '
      f'{"" if max(np.abs(y).max() for y in ys) < 2**15 else "NOT "}fit)')
for i in (1, 2, 3):
    ref = conv(pad(X[i]))
    e = ys[i] - ref
    mse = np.mean(e.astype(float) ** 2)
    sqnr = 'inf' if mse == 0 else f'{10 * np.log10(np.mean(ref.astype(float) ** 2) / mse):.1f} dB'
    sat = np.mean((dx_raw[i - 1] < -8) | (dx_raw[i - 1] > 7))
    print(f'Y{i}: max err {np.abs(e).max()}, MSE {mse:.3g}, SQNR {sqnr}, '
          f'dX{i} saturated {100 * sat:.2f}%, zero {100 * np.mean(dx_raw[i - 1] == 0):.1f}%')
print(f'passes: conventional {2 * 4 * K * K} (2 per frame x 4 frames x {K * K} kij), '
      f'differential {(2 + 3) * K * K} (2 + 3) x {K * K} kij')
