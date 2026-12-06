# PHOTO AI CORE — training foundation

This is the model-training workstream, separate from the future iOS application.

## What we are building

The first practical model is an identity-adaptation experiment: an open-weight diffusion base model plus a trainable LoRA adapter. This is **not** a foundation model trained from scratch and is not yet a complete photo editor. The longer-term system will need separate work for identity consistency, anatomy/pose understanding, image editing, evaluation and inference.

## Files

- `PHOTO_AI_CORE_Kaggle.ipynb`: GPU setup notebook, pinned Diffusers trainer, explicit configuration, guarded training cell and artifact export.
- `config.example.json`: example training settings.
- `prepare_dataset.py`: validates and inventories images locally; it does not upload them.
- `train_lora.py`: command-line launcher for a reviewed Diffusers trainer.
- `infer.py`: GPU-only inference entry point for a completed LoRA adapter.
- `requirements.txt`: Python dependencies.

## Run order

1. Open the Kaggle notebook and enable a GPU accelerator.
2. Run the environment and trainer checks. The notebook keeps `RUN_TRAINING = False` by default.
3. Before uploading any personal image, review the GPU host's privacy, retention, access and deletion terms, and the base model's licence and access conditions.
4. Only after that review, place an authorized dataset in the private runtime folder, inspect the dataset, and explicitly enable training.
5. Export the adapter and evaluate it against held-out images. A completed training process does not prove identity fidelity.

## Non-negotiable safeguards

- No personal photos, private manifests, passwords, API keys or access tokens in this GitHub repository.
- Do not upload identity images to a third party until its terms have been reviewed and the user has explicitly approved that location.
- Keep model weights, configuration, version information and evaluation results portable so the work can move to another GPU host.
- A small LoRA is only an initial experiment. It does not by itself provide reliable facial/body identity preservation or high-quality editing.
