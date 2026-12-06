#!/bin/bash
# Correcciones de compilación aplicadas después de reconstruir el proyecto.
# Son idempotentes: si el fragmento ya está corregido, no hace nada.
set -euo pipefail

python3 - <<'PY'
import pathlib

def sustituir(ruta, viejo, nuevo):
    p = pathlib.Path(ruta)
    if not p.exists():
        print("aviso: no existe", ruta)
        return
    t = p.read_text()
    if viejo not in t:
        print("aviso: ya aplicado o distinto en", ruta)
        return
    p.write_text(t.replace(viejo, nuevo, 1))
    print("corregido", ruta)

sustituir("Sources/Imaging/EditPipeline.swift",
  "let softened = output.applyingGaussianBlur(radius: radius).cropped(to: extent)",
  "let softened = output.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: extent)")

sustituir("Sources/Analysis/MaskBuilder.swift",
  "        return mask\n            .applyingGaussianBlur(radius: feather)\n            .cropped(to: mask.extent)",
  "        return mask\n            .clampedToExtent()\n            .applyingGaussianBlur(sigma: feather)\n            .cropped(to: mask.extent)")

sustituir("Sources/Models/Models.swift",
  "            if let decoded = try? c.decodeIfPresent(Double.self, forKey: key), let number = decoded {\n                return number\n            }",
  "            if let decoded = try? c.decodeIfPresent(Double.self, forKey: key) {\n                return decoded\n            }")

sustituir("Sources/Models/Models.swift",
  "        if let decoded = try? c.decodeIfPresent(Int.self, forKey: .rotation), let number = decoded {\n            rotation = number\n        } else {",
  "        if let decoded = try? c.decodeIfPresent(Int.self, forKey: .rotation) {\n            rotation = decoded\n        } else {")
PY

echo "Correcciones listas"
