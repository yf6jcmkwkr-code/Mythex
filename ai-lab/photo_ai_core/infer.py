#!/usr/bin/env python3
"""Generate a test image with a trained PHOTO AI CORE LoRA adapter."""
from __future__ import annotations

import argparse
from pathlib import Path

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-model", required=True, help="Exact base model ID or local path used for training")
    parser.add_argument("--adapter", required=True, help="Directory containing pytorch_lora_weights.safetensors")
    parser.add_argument("--prompt", required=True)
    parser.add_argument("--negative-prompt", default="deformed, distorted, extra fingers, bad anatomy, blurry")
    parser.add_argument("--output", default="photo_ai_core_test.png")
    parser.add_argument("--steps", type=int, default=30)
    parser.add_argument("--guidance", type=float, default=7.0)
    parser.add_argument("--seed", type=int, default=42)
    args = parser.parse_args()

    try:
        import torch
        from diffusers import StableDiffusionPipeline
    except ImportError as exc:
        raise SystemExit("Install requirements.txt in the GPU environment first.") from exc

    if not torch.cuda.is_available():
        raise SystemExit("CUDA GPU not detected. Inference is stopped; no CPU fallback.")
    adapter = Path(args.adapter).expanduser().resolve()
    weights = adapter / "pytorch_lora_weights.safetensors"
    if not weights.is_file():
        raise SystemExit(f"LoRA weights not found: {weights}")

    pipe = StableDiffusionPipeline.from_pretrained(
        args.base_model, torch_dtype=torch.float16, safety_checker=None
    )
    pipe.load_lora_weights(str(adapter))
    pipe = pipe.to("cuda")
    pipe.enable_attention_slicing()
    generator = torch.Generator(device="cuda").manual_seed(args.seed)
    image = pipe(
        prompt=args.prompt,
        negative_prompt=args.negative_prompt,
        num_inference_steps=args.steps,
        guidance_scale=args.guidance,
        generator=generator,
    ).images[0]
    output = Path(args.output).expanduser().resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    image.save(output)
    print(f"Generated test image: {output}")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
