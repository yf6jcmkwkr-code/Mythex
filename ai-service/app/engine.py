from __future__ import annotations

import os
import threading
import uuid
from pathlib import Path

import torch
from PIL import Image
from diffusers import StableDiffusionImg2ImgPipeline


class PhotoAIEngine:
    """Single-GPU inference engine. Adapter loading and generation are serialized
    so one customer's LoRA can never leak into another customer's request.
    """

    def __init__(self) -> None:
        self.lock = threading.Lock()
        self.pipeline = None
        self.active_adapter: str | None = None
        self.device = os.getenv("DEVICE", "cuda")
        self.adapter_root = Path(os.getenv("ADAPTER_ROOT", "/data/adapters")).resolve()

    def load(self) -> None:
        if self.device == "cuda" and not torch.cuda.is_available():
            raise RuntimeError("CUDA GPU unavailable; refusing CPU fallback.")
        model_id = os.getenv("BASE_MODEL_ID", "stable-diffusion-v1-5/stable-diffusion-v1-5")
        revision = os.getenv("BASE_MODEL_REVISION")
        kwargs = {
            "torch_dtype": torch.float16 if self.device == "cuda" else torch.float32,
            "cache_dir": os.getenv("MODEL_CACHE", "/models"),
        }
        if revision:
            kwargs["revision"] = revision
        token = os.getenv("HF_TOKEN")
        if token:
            kwargs["token"] = token
        self.pipeline = StableDiffusionImg2ImgPipeline.from_pretrained(model_id, **kwargs)
        if self.pipeline.safety_checker is None or self.pipeline.feature_extractor is None:
            raise RuntimeError("Safety checker and feature extractor must remain enabled.")
        if self.device == "cuda":
            self.pipeline = self.pipeline.to("cuda")
            self.pipeline.enable_attention_slicing()
            self.pipeline.enable_vae_slicing()

    def edit(self, user_id: str, source: Image.Image, prompt: str,
             negative_prompt: str, strength: float, steps: int, seed: int) -> Image.Image:
        if self.pipeline is None:
            raise RuntimeError("Model is not loaded")
        try:
            account_id = str(uuid.UUID(user_id))
        except (ValueError, AttributeError) as exc:
            raise ValueError("Invalid authenticated account identifier") from exc
        adapter_dir = (self.adapter_root / account_id).resolve()
        if self.adapter_root not in adapter_dir.parents:
            raise ValueError("Invalid user adapter path")
        weights = adapter_dir / "pytorch_lora_weights.safetensors"
        if not weights.is_file():
            raise FileNotFoundError("This account has no trained identity profile yet")

        with self.lock:
            adapter_name = "customer_" + account_id.replace("-", "")
            if self.active_adapter:
                self.pipeline.unload_lora_weights()
                self.active_adapter = None
            self.pipeline.load_lora_weights(
                str(adapter_dir),
                weight_name=weights.name,
                adapter_name=adapter_name,
            )
            self.pipeline.set_adapters(adapter_name)
            self.active_adapter = adapter_name

            original_size = source.size
            image = source.convert("RGB")
            image.thumbnail((512, 512), Image.Resampling.LANCZOS)
            canvas = Image.new("RGB", (512, 512), "white")
            canvas.paste(image, ((512-image.width)//2, (512-image.height)//2))
            generator = torch.Generator(device=self.device).manual_seed(seed)
            result = self.pipeline(
                prompt=prompt,
                negative_prompt=negative_prompt,
                image=canvas,
                strength=strength,
                num_inference_steps=steps,
                guidance_scale=6.5,
                generator=generator,
            )
            if result.nsfw_content_detected and result.nsfw_content_detected[0]:
                raise ValueError("The generated image was blocked by the safety checker")
            return result.images[0].resize(original_size, Image.Resampling.LANCZOS)


engine = PhotoAIEngine()
