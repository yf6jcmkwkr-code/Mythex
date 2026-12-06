#!/usr/bin/env python3
"""Launch a reproducible DreamBooth-LoRA training run in a GPU environment.

This script orchestrates the upstream Diffusers trainer. It does not send images
to an inference API. The selected GPU notebook host still has access to its
runtime storage, so review that host's privacy terms before placing personal
images there.
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

DEFAULT_CONFIG = Path(__file__).with_name("config.example.json")

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", default=str(DEFAULT_CONFIG))
    parser.add_argument("--script", help="Path to train_dreambooth_lora.py from Diffusers")
    args = parser.parse_args()

    config_path = Path(args.config).expanduser().resolve()
    config = json.loads(config_path.read_text(encoding="utf-8"))
    dataset = Path(config["dataset_dir"]).expanduser()
    output = Path(config["output_dir"]).expanduser()
    if not dataset.is_dir():
        raise SystemExit(f"Dataset folder not found: {dataset}")
    images = [p for p in dataset.iterdir() if p.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"}]
    if len(images) < 5:
        raise SystemExit("At least 5 approved images are required before training; 10–20 varied images are a better first experiment.")
    if not os.path.isdir("/dev"):
        raise SystemExit("This launcher expects a Linux GPU runtime.")
    try:
        import torch
    except ImportError as exc:
        raise SystemExit("PyTorch is missing. Install requirements.txt first.") from exc
    if not torch.cuda.is_available():
        raise SystemExit("No CUDA GPU detected. Stop here rather than silently training on CPU.")
    print(f"GPU: {torch.cuda.get_device_name(0)}")
    print(f"VRAM: {torch.cuda.get_device_properties(0).total_memory / (1024**3):.1f} GiB")

    trainer = Path(args.script).expanduser().resolve() if args.script else None
    if not trainer or not trainer.is_file():
        raise SystemExit(
            "Provide --script with the reviewed Diffusers train_dreambooth_lora.py path. "
            "The upstream trainer is intentionally not downloaded or executed implicitly."
        )

    output.mkdir(parents=True, exist_ok=True)
    command = [
        sys.executable, str(trainer),
        "--pretrained_model_name_or_path", config["base_model"],
        "--instance_data_dir", str(dataset),
        "--output_dir", str(output),
        "--instance_prompt", config["instance_prompt"],
        "--resolution", str(config["image_size"]),
        "--train_batch_size", str(config["train_batch_size"]),
        "--gradient_accumulation_steps", str(config["gradient_accumulation_steps"]),
        "--learning_rate", str(config["learning_rate"]),
        "--max_train_steps", str(config["max_train_steps"]),
        "--checkpointing_steps", str(config["checkpointing_steps"]),
        "--rank", str(config["rank"]),
        "--gradient_checkpointing",
        "--use_8bit_adam",
        "--mixed_precision", config["mixed_precision"],
        "--seed", str(config["seed"])
    ]
    manifest = {
        "base_model": config["base_model"],
        "instance_prompt": config["instance_prompt"],
        "image_count": len(images),
        "training_command": command,
        "status": "launched",
        "warning": "Record licence, dataset consent, runtime privacy and evaluation results before treating this adapter as usable."
    }
    (output / "run_manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    subprocess.run(command, check=True)
    manifest["status"] = "completed"
    (output / "run_manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"Training completed. Adapter artifacts: {output}")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
