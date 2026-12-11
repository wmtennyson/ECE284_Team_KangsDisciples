# NLP mapping software

[NLP_Quant_Training.ipynb](NLP_Quant_Training.ipynb) contains the training and mapping flow. `models/` contains the sentiment network and supporting quantized layers. `final_trained_model/` holds the dense and 2:4 SentimentNet checkpoints. `nlp_export.py` and `nlp_export_workload.py` write the workloads, and `nlp_feedback.py` evaluates results returned by the hardware.
