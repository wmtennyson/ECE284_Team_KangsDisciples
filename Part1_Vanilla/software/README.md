# Vanilla VGG16 software

[VGGNet_Quantization_Aware_Training.ipynb](VGGNet_Quantization_Aware_Training.ipynb) contains training and reconstruction checks for the squeezed VGG16 layer. The model definitions are in `models/` and the dense checkpoint is in `trained_models/`. The `final_trained_model/` directory link supplies the checkpoint path used by the notebook.

`x_int.npy`, `w_int.npy` and `psum_int.npy` are the integer input, weight and reference-output arrays. `gen_random.py` generates additional dense regression vectors.
