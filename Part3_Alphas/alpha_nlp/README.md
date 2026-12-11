# Alpha 7 · NLP mapping

- **Idea**: map the 64×64 feed-forward layer of a quantized SST-2 sentiment classifier onto our accelerator, to show it runs a workload other than VGG16.
- **Type**: software. It runs on the alpha 6 hardware, in [../alpha_ctrl/hardware](../alpha_ctrl/hardware/), so this folder has no `hardware/`.
- **Files**: `software/NLP_Quant_Training.ipynb` trains and maps the model. `software/models/` has the network. `software/final_trained_model/` has the dense and 2:4 checkpoints. `nlp_export.py` and `nlp_export_workload.py` write the workloads, and `nlp_feedback.py` evaluates the results returned by the hardware.
- **How to run**: open `software/NLP_Quant_Training.ipynb`. The batch runner for the hardware is `../alpha_ctrl/hardware/sim/test/run_nlp_batch.py`.
- **Result**: see the notebook outputs and the report.
