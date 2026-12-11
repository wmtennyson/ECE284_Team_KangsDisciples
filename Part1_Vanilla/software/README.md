# Part1_Vanilla/software

Project Part 1, Step 1.

## What is here

- [VGG16_Quantization_Aware_Training.ipynb](VGG16_Quantization_Aware_Training.ipynb): the training and verification notebook for VGG16 with 4-bit weights and 4-bit activations. It also writes the text files in `../hardware/sim/` (`activation.txt`, `weight_kij0.txt` to `weight_kij8.txt`, `psum.txt`).
- `models/`: the model and quantization files (`vgg_quant.py`, `quant_layer.py`).
- `trained_models/`: the trained checkpoint, `VGG16_quant_8x8_92.45_model.pth`. `final_trained_model` is a link to the same folder, for the checkpoint path the notebook uses.
- `x_int.npy`, `w_int.npy`, `psum_int.npy`: the integer activations, weights and reference outputs of the squeezed layer.
- `gen_random.py`: writes random `activation.txt`, `weight_kij0.txt` to `weight_kij8.txt` and `psum.txt` cases for the hardware regression. Usage: `python3 gen_random.py <out_dir> <seed>`.

## What the notebook shows

- Test accuracy above 90% with 4-bit weights and 4-bit activations: 92.36% when the saved checkpoint is reloaded (92.45% best during training).
- The output of `print(model)`, with the squeezed convolution layer at 8 input and 8 output channels and no batch normalization after it (conv → ReLU).
- The error between `psum_recovered` (including ReLU) and the next layer's pre-hooked input: 3.7e-8, well below 1e-3.

The template also asks for `VGG16_Quantization_Aware_Training.pdf`, the notebook exported to PDF with all cell outputs visible, in this folder.
