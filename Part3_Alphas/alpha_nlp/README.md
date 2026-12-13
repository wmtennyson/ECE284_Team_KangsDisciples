# Alpha 7 · NLP mapping

- **Idea**: run a transformer encoder block (SST-2 sentiment classifier) on the 8×8 array: the six linear layers and both attention products.
- **Type**: software and hardware. The hardware is the alpha 6 design plus signed activations in the MACs and a ReLU bypass in the SFU.
- **How to run**: `cd hardware/sim`, `iveri filelist`, `irun` for the base layer. [hardware/README.md](hardware/README.md) has the NLP layers and [software/README.md](software/README.md) the validation set flow.
- **Result**: on all 872 validation sentences, every hardware output is bit-exact and every prediction matches PyTorch.

| Mapping | Share of multiplies | Accuracy | Cycles/token, no options | Cycles/token, all options |
|---|---|---|---|---|
| Second feed-forward layer (FF2) only | 14.8% | 82.22% | 514.4 | 247.9 |
| Six linear layers | 88.7% | 82.00% | 3086.4 | 1487.2 |
| Six linear layers + attention products | 99.98% | 82.00% | 3598.0 | 1744.8 |

Softmax, LayerNorm, residual additions, biases, pooling and the final classifier stay in Python. Cycle counts exclude loading each sentence's keys and values into memory.
