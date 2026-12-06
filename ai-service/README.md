# PHOTO AI STUDIO — AI inference service (foundation)

This is the first real inference service layer for PHOTO AI STUDIO. It is separate from the iOS client and from the synthetic Kaggle smoke test.

## What it does

- Validates Supabase Auth access tokens against the project's JWKS endpoint.
- Derives the customer identity from the verified JWT subject; the client cannot choose another user's ID.
- Loads Stable Diffusion 1.5 and keeps the model safety checker enabled.
- Loads only the LoRA adapter under that authenticated user's private adapter directory.
- Serializes adapter switching and generation on a single GPU to prevent cross-account adapter contamination.
- Accepts JPEG/PNG/WEBP input and returns a no-store PNG response. The uploaded source image is processed in memory and is not written to disk by this API.

## Required deployment configuration

Set `SUPABASE_URL`, `BASE_MODEL_ID`, `BASE_MODEL_REVISION`, `MODEL_CACHE`, `ADAPTER_ROOT`, and `DEVICE=cuda`. Mount a persistent, access-controlled volume at `ADAPTER_ROOT` and place each customer's completed adapter at:

```
/data/adapters/<verified-supabase-user-uuid>/pytorch_lora_weights.safetensors
```

The service must run on a GPU host with NVIDIA Container Toolkit. Do not expose it publicly until TLS, rate limiting, request quotas, monitoring, backup/deletion controls and private adapter storage are configured. Never put Supabase service-role keys, signing secrets, or customer photos in this repository.

## Run locally

1. Copy `.env.example` to `.env` and configure Supabase Auth.
2. Install a PyTorch build compatible with the host's NVIDIA driver, then install `requirements.txt`.
3. Put a trained adapter in the account-specific directory above.
4. Run `uvicorn app.main:app --host 0.0.0.0 --port 8000`.

## Important limitations

This is an inference foundation, not the finished PHOTO AI STUDIO product. It does not yet create Master Profiles, train adapters, manage cloud storage, or provide the iOS UI. The current Stable Diffusion 1.5 + LoRA experiment is a starting point and cannot guarantee exact face/body identity preservation. The model licence and all deployment-provider privacy terms must be reviewed before commercial launch. The synthetic smoke test did not train on a real person.
