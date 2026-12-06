# PHOTO AI CORE — training foundation

This directory is the first executable model-training foundation. It is deliberately separate from the iOS app.

## What v0.1 is

A private, task-specific identity-adaptation pipeline built on an openly available diffusion base model and a trainable LoRA adapter. We are **not** training a foundation model from zero. We are building our own training code, configuration, dataset preparation rules, adapter weights, evaluation and later inference pipeline.

The first milestone is a reproducible training run that:
1. checks the compute environment and available VRAM;
2. validates a user-provided image folder without copying photos into this repository;
3. trains a small LoRA adapter locally in the selected GPU runtime;
4. saves adapter weights, config and a run manifest as portable artifacts;
5. records the base-model identifier, versions, parameters and metrics.

## Important boundaries

- No personal photos are committed to GitHub.
- Do not upload personal photos to a third-party GPU service until its privacy terms, retention, access controls and deletion conditions have been reviewed.
- Never put passwords, API keys or access tokens in this repository or in chat.
- The example base model is configurable. Its licence and access terms must be checked before use.
- A successful script run is not proof of likeness or editing quality. That requires a separate evaluation set and human review.
- A LoRA adapter is an initial identity adaptation experiment, not yet a complete photo-editing intelligence.

## Current files

- `config.example.json`: explicit, editable training settings.
- `prepare_dataset.py`: validates and inventories local images; it does not upload them.
- `train_lora.py`: launches the pinned Diffusers SD 1.5 DreamBooth-LoRA training script in the GPU runtime.
- `requirements.txt`: training dependencies.

## First milestone

Run the environment check already present at `../00_environment_check.ipynb`. Only after the GPU and storage are verified, review the data-hosting terms and choose a private training location. Then prepare a small consented image set and train an initial adapter. No photos are required for the code setup itself.
