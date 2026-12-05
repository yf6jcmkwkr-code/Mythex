#!/bin/bash
#
# install-device.sh · Photo AI Studio
#
# Instala la app en un iPhone conectado por cable, sin App Store y sin TestFlight.
# Usa devicectl (Xcode 15 o superior).
#
# Uso:
#   1) Conecta el iPhone, desbloquéalo y confía en el Mac.
#   2) bash scripts/install-device.sh              → lista los dispositivos y sale.
#   3) bash scripts/install-device.sh <UDID>       → instala en ese dispositivo.
#
# La app compilada está en build/PhotoAIStudio.xcarchive/Products/Applications/PhotoAIStudio.app
# o dentro del .ipa exportado (descomprímelo si hace falta).
#

set -euo pipefail

APP_PATH="${APP_PATH:-build/PhotoAIStudio.xcarchive/Products/Applications/PhotoAIStudio.app}"
UDID="${1:-}"

if ! command -v xcrun >/dev/null 2>&1; then
  echo "✗ Este script necesita macOS con Xcode."
  exit 1
fi

if [ -z "$UDID" ]; then
  echo "Dispositivos conectados:"
  xcrun devicectl list devices
  echo ""
  echo "Vuelve a ejecutarlo con el identificador del iPhone:"
  echo "  bash scripts/install-device.sh <UDID>"
  exit 0
fi

if [ ! -d "$APP_PATH" ]; then
  echo "✗ No encuentro la app en $APP_PATH"
  echo "  Compila antes con: bash scripts/build-ipa.sh"
  exit 1
fi

echo "→ Instalando en $UDID…"
xcrun devicectl device install app --device "$UDID" "$APP_PATH"

echo ""
echo "✓ Instalada. Si es la primera vez, en el iPhone confía en el desarrollador:"
echo "  Ajustes ▸ General ▸ VPN y gestión de dispositivos."
