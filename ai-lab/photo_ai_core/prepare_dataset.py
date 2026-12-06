#!/usr/bin/env python3
"""Validate a local identity-image folder without uploading or copying images."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image, UnidentifiedImageError

EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}

def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--images", required=True, help="Local folder containing approved training images")
    parser.add_argument("--output", default="dataset_manifest.json", help="Manifest path; keep it private")
    args = parser.parse_args()

    root = Path(args.images).expanduser().resolve()
    if not root.is_dir():
        raise SystemExit(f"Image directory does not exist: {root}")

    files = sorted(p for p in root.rglob("*") if p.is_file() and p.suffix.lower() in EXTENSIONS)
    if not files:
        raise SystemExit("No supported images found. Supported: JPG, PNG, WEBP.")

    records = []
    errors = []
    for path in files:
        try:
            with Image.open(path) as image:
                image.verify()
            with Image.open(path) as image:
                width, height = image.size
                if width < 256 or height < 256:
                    errors.append({"file": path.name, "error": "Image smaller than 256 px on one side"})
                    continue
                records.append({
                    "file": str(path),
                    "sha256": sha256_file(path),
                    "width": width,
                    "height": height,
                    "format": image.format,
                    "caption": "photo of coreperson"
                })
        except (UnidentifiedImageError, OSError) as exc:
            errors.append({"file": path.name, "error": str(exc)})

    manifest = {
        "dataset_root": str(root),
        "image_count": len(records),
        "records": records,
        "errors": errors,
        "note": "Private manifest: do not commit to a public or shared repository."
    }
    output = Path(args.output).expanduser().resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"Valid images: {len(records)}")
    print(f"Rejected files: {len(errors)}")
    print(f"Private manifest written to: {output}")
    if len(records) < 5:
        print("WARNING: fewer than 5 usable images; this is not enough for a reliable identity adapter.")
    return 0 if records else 2

if __name__ == "__main__":
    raise SystemExit(main())
