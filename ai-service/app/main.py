from __future__ import annotations

import io

from contextlib import asynccontextmanager
from fastapi import Depends, FastAPI, File, Form, HTTPException, UploadFile
from fastapi.responses import StreamingResponse
from PIL import Image, UnidentifiedImageError

from .engine import engine
from .security import authenticated_user


@asynccontextmanager
async def lifespan(app: FastAPI):
    engine.load()
    yield


app = FastAPI(
    title="PHOTO AI STUDIO — Private Inference API",
    version="0.1.0",
    description="Per-account identity LoRA inference. Requires authenticated Supabase users and a CUDA GPU.",
    lifespan=lifespan,
)


@app.get("/health")
def health():
    return {"status": "ok", "model_loaded": engine.pipeline is not None}


@app.get("/v1/me")
def me(user_id: str = Depends(authenticated_user)):
    return {"user_id": user_id, "profile_isolated": True}


@app.post("/v1/edit")
async def edit_photo(
    image: UploadFile = File(...),
    prompt: str = Form(..., min_length=3, max_length=1200),
    negative_prompt: str = Form("deformed, distorted, blurry, low quality", max_length=1200),
    strength: float = Form(0.35, ge=0.1, le=0.75),
    steps: int = Form(25, ge=10, le=50),
    seed: int = Form(42, ge=0, le=2147483647),
    user_id: str = Depends(authenticated_user),
):
    if image.content_type not in {"image/jpeg", "image/png", "image/webp"}:
        raise HTTPException(status_code=415, detail="Only JPEG, PNG and WEBP are accepted")
    # Read at most 15 MB + 1 byte; do not load an unbounded upload into memory.
    raw = await image.read(15 * 1024 * 1024 + 1)
    if len(raw) > 15 * 1024 * 1024:
        raise HTTPException(status_code=413, detail="Image exceeds 15 MB")
    try:
        with Image.open(io.BytesIO(raw)) as opened:
            opened.verify()
        with Image.open(io.BytesIO(raw)) as opened:
            if opened.width < 256 or opened.height < 256:
                raise HTTPException(status_code=422, detail="Image must be at least 256 px on each side")
            source = opened.copy()
    except (UnidentifiedImageError, OSError) as exc:
        raise HTTPException(status_code=422, detail="Invalid image file") from exc

    try:
        result = engine.edit(user_id, source, prompt, negative_prompt, strength, steps, seed)
    except FileNotFoundError as exc:
        raise HTTPException(status_code=409, detail="Create and train your private Master Profile before editing") from exc
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=500, detail="Image generation failed") from exc

    output = io.BytesIO()
    result.save(output, format="PNG", optimize=True)
    output.seek(0)
    return StreamingResponse(
        output,
        media_type="image/png",
        headers={"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"},
    )
