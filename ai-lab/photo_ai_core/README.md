# PHOTO AI CORE — training foundation

This is the model-training workstream, separate from the future iOS application.

## What we are building

The first practical model is an identity-adaptation experiment: an open-weight diffusion base model plus a trainable LoRA adapter. This is **not** a foundation model trained from scratch and is not yet a complete photo editor. The longer-term system will need separate work for identity consistency, anatomy/pose understanding, image editing, evaluation and inference.

## Files

- `PHOTO_AI_CORE_00_GPU_VALIDATION.ipynb`: isolated GPU validation with synthetic data.
- `PHOTO_AI_CORE_01_DIFFUSERS_LORA_COMPATIBILITY.ipynb`: dependency, CUDA and trainer compatibility checks.
- `PHOTO_AI_CORE_02_LORA_SMOKE_TEST.ipynb`: end-to-end model download, short LoRA training, adapter reload and inference using generated synthetic illustrations only.
- `PHOTO_AI_CORE_Kaggle.ipynb`: earlier guarded setup notebook; retained for reference.
- `config.example.json`: example training settings.
- `prepare_dataset.py`: validates and inventories images locally; it does not upload them.
- `train_lora.py`: command-line launcher for a reviewed Diffusers trainer.
- `infer.py`: GPU-only inference entry point for a completed LoRA adapter.
- `requirements.txt`: Python dependencies.

## Run order

1. Run phase 0 to validate the GPU.
2. Run phase 1 to validate the Diffusers/LoRA software stack.
3. Run phase 2 to test the full training and inference path with synthetic images. Enable a Kaggle GPU and Internet; the base model download requires several GB.
4. Review the GPU host's privacy, retention, access and deletion terms, and the base model's licence and access conditions before considering any personal dataset.
5. Only after that review and explicit approval, prepare a private, authorized dataset and conduct a separately evaluated identity experiment.

## Non-negotiable safeguards

- No personal photos, private manifests, passwords, API keys or access tokens in this GitHub repository.
- The synthetic smoke test must never read or upload a personal-image folder.
- Do not upload identity images to a third party until its terms have been reviewed and the user has explicitly approved that location.
- Keep model weights, configuration, version information and evaluation results portable so the work can move to another GPU host.
- A small LoRA is only an initial experiment. It does not by itself provide reliable facial/body identity preservation or high-quality editing.
