#!/bin/bash
#
# build-ipa.sh · Photo AI Studio
#
# Compila y firma la app en un Mac con Xcode y deja un .ipa listo para instalar
# en tus iPhone. No toca App Store Connect, ni TestFlight, ni ninguna tienda.
#
# Uso:
#   bash scripts/build-ipa.sh [ruta/al/ExportOptions.plist]
#
# Requisitos:
#   - macOS con Xcode instalado (xcodebuild en el PATH).
#   - Tu certificado de firma en el Llavero del Mac.
#   - Signing/ExportOptions.plist relleno con tu Team ID y tu perfil.
#

set -euo pipefail

PROJECT_NAME="PhotoAIStudio"
SCHEME="PhotoAIStudio"
CONFIGURATION="Release"
BUILD_DIR="build"
EXPORT_PLIST="${1:-Signing/ExportOptions.plist}"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "✗ Este script necesita macOS con Xcode. No se puede ejecutar en otro sistema."
  exit 1
fi

if [ ! -f "$EXPORT_PLIST" ]; then
  echo "✗ No encuentro $EXPORT_PLIST. Rellénalo con tu Team ID y tu perfil."
  exit 1
fi

# Si existe project.yml pero no hay .xcodeproj, lo generamos con XcodeGen.
if [ ! -d "${PROJECT_NAME}.xcodeproj" ] && [ -f "project.yml" ]; then
  if command -v xcodegen >/dev/null 2>&1; then
    echo "→ Generando el proyecto con XcodeGen…"
    xcodegen generate
  else
    echo "✗ No hay ${PROJECT_NAME}.xcodeproj y XcodeGen no está instalado."
    echo "  Instálalo con: brew install xcodegen"
    echo "  O crea el proyecto a mano siguiendo el README (Opción A)."
    exit 1
  fi
fi

echo "→ Archivando ${PROJECT_NAME} (${CONFIGURATION})…"
mkdir -p "$BUILD_DIR"
xcodebuild \
  -project "${PROJECT_NAME}.xcodeproj" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "generic/platform=iOS" \
  -archivePath "${BUILD_DIR}/${PROJECT_NAME}.xcarchive" \
  archive

echo "→ Exportando el .ipa firmado…"
rm -rf "${BUILD_DIR}/ipa"
xcodebuild \
  -exportArchive \
  -archivePath "${BUILD_DIR}/${PROJECT_NAME}.xcarchive" \
  -exportPath "${BUILD_DIR}/ipa" \
  -exportOptionsPlist "$EXPORT_PLIST"

echo ""
echo "✓ Listo. IPA firmada en: ${BUILD_DIR}/ipa/"
echo "  Instálala sin tienda con: bash scripts/install-device.sh"
