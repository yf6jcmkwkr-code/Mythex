#!/bin/bash
#
# ci/build.sh · Photo AI Studio
#
# Compila, firma e instala sin depender de QUÉ certificado tengas. El script lee el
# perfil de aprovisionamiento y se adapta solo:
#
#   · perfil de empresa (In-House)  → exporta con método enterprise, instala en cualquier iPhone
#   · perfil Ad Hoc                 → método ad-hoc, solo en los UDID del perfil
#   · perfil de desarrollo          → método development, solo en los UDID del perfil
#   · identificador comodín         → conserva el de la app si encaja
#   · identificador explícito       → compila con el del perfil (lo dice en el registro)
#
# Funciona con un certificado propio y con uno compartido tipo Singulous: para la firma
# manda el perfil, no la marca del servicio.
#
# Variables (todas opcionales; si faltan, se usan el llavero y los perfiles ya instalados):
#   CERT_B64        certificado .p12 en base64
#   P12_PASSWORD    contraseña del .p12
#   PROFILE_B64     perfil .mobileprovision en base64
#   BUNDLE_ID       identificador preferido de la app
#   PROFILE_SPECIFIER  nombre exacto del perfil, si hay varios
#   SITE_BASE_URL   dirección pública de la página de instalación
#   GH_TOKEN        si existe, publica la página en la rama gh-pages
#

set -euo pipefail

PREFERIDO="${BUNDLE_ID:-com.yf6jcmkwkr-code.photoaistudio}"
PERFILES="$HOME/Library/MobileDevice/Provisioning Profiles"
TRABAJO="$(mktemp -d)"
DECODIFICADOS="$TRABAJO/decodificados"
mkdir -p "$PERFILES" "$DECODIFICADOS"

if [ -n "${SITE_BASE_URL:-}" ]; then
  BASE="${SITE_BASE_URL%/}"
elif [ -n "${GITHUB_REPOSITORY:-}" ]; then
  BASE="https://${GITHUB_REPOSITORY_OWNER}.github.io/${GITHUB_REPOSITORY#*/}"
else
  BASE="https://yf6jcmkwkr-code.github.io/Mythex"
fi

echo "→ 1/6 · Certificado y perfiles"
if [ -n "${CERT_B64:-}" ]; then
  : "${P12_PASSWORD:?Falta P12_PASSWORD para abrir el certificado}"
  security create-keychain -p actions build.keychain 2>/dev/null || true
  security default-keychain -s build.keychain
  security unlock-keychain -p actions build.keychain
  security set-keychain-settings -lut 21600 build.keychain
  python3 -c "import base64,os,pathlib; pathlib.Path('$TRABAJO/certificado.p12').write_bytes(base64.b64decode(os.environ['CERT_B64']))"
  security import "$TRABAJO/certificado.p12" -k build.keychain -P "$P12_PASSWORD" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k actions build.keychain >/dev/null
  echo "   certificado importado desde CERT_B64"
else
  echo "   sin CERT_B64: se usa el certificado que ya esté en el llavero"
fi

if [ -n "${PROFILE_B64:-}" ]; then
  python3 -c "import base64,os,pathlib; pathlib.Path('$PERFILES/compartido.mobileprovision').write_bytes(base64.b64decode(os.environ['PROFILE_B64']))"
  echo "   perfil instalado desde PROFILE_B64"
fi

echo "→ 2/6 · Leyendo los perfiles"
total=0
for archivo in "$PERFILES"/*.mobileprovision; do
  [ -e "$archivo" ] || continue
  total=$((total + 1))
  if ! security cms -D -i "$archivo" > "$DECODIFICADOS/p${total}.plist" 2>/dev/null; then
    rm -f "$DECODIFICADOS/p${total}.plist"
  fi
done
if [ "$total" -eq 0 ]; then
  echo "✗ No hay ningún perfil .mobileprovision instalado."
  echo "  Sube tu perfil en la pantalla de firma del servicio de compilación, o define PROFILE_B64."
  exit 1
fi

DETECT_OK=0
eval "$(python3 ci/detect_signing.py --dir "$DECODIFICADOS" --bundle "$PREFERIDO" --shell)"
if [ "$DETECT_OK" != "1" ]; then
  echo "✗ Perfil no utilizable: ${DETECT_ERROR:-motivo desconocido}"
  exit 1
fi
echo "   perfil:  $PROFILE_NAME"
echo "   tipo:    $PROFILE_TIPO"
echo "   método:  $EXPORT_METHOD"
echo "   app:     $BUNDLE_ID"

if [ -n "${PROFILE_DIAS:-}" ] && [ "$PROFILE_DIAS" -lt 0 ]; then
  echo "✗ El perfil está caducado desde hace $((PROFILE_DIAS * -1)) días."
  exit 1
fi

echo "→ 3/6 · Buscando la identidad de firma en el llavero"
LISTA="$(security find-identity -v -p codesigning || true)"
IDENTIDAD=""
for sha in ${CERT_SHA1:-}; do
  linea="$(printf '%s\n' "$LISTA" | grep -i "$sha" || true)"
  if [ -n "$linea" ]; then
    IDENTIDAD="$(printf '%s\n' "$linea" | sed -n 's/.*"\(.*\)".*/\1/p')"
    break
  fi
done
if [ -z "$IDENTIDAD" ]; then
  case "$EXPORT_METHOD" in
    development)
      IDENTIDAD="$(printf '%s\n' "$LISTA" | sed -n 's/.*"\(Apple Development: .*\)"/\1/p' | head -1)"
      ;;
    *)
      IDENTIDAD="$(printf '%s\n' "$LISTA" | sed -n 's/.*"\(\(Apple\|iPhone\) Distribution: .*\)"/\1/p' | head -1)"
      ;;
  esac
fi
if [ -z "$IDENTIDAD" ]; then
  echo "✗ El certificado del perfil no está en el llavero."
  echo "  Sube el .p12 junto al perfil, o define CERT_B64 y P12_PASSWORD."
  exit 1
fi
echo "   $IDENTIDAD"

echo "→ 4/6 · Generando el proyecto"
if ! command -v xcodegen >/dev/null 2>&1; then
  brew install xcodegen
fi
xcodegen generate

echo "→ 5/6 · Compilando y firmando"
EXPORT_METHOD="$EXPORT_METHOD" BUNDLE_ID="$BUNDLE_ID" PROFILE_NAME="$PROFILE_NAME" \
PROFILE_TEAM="$PROFILE_TEAM" IDENTIDAD="$IDENTIDAD" python3 - <<'PY'
import os, plistlib
datos = {
    "method": os.environ["EXPORT_METHOD"],
    "signingStyle": "manual",
    "teamID": os.environ["PROFILE_TEAM"],
    "signingCertificate": os.environ["IDENTIDAD"],
    "provisioningProfiles": {os.environ["BUNDLE_ID"]: os.environ["PROFILE_NAME"]},
    "destination": "export",
    "stripSwiftSymbols": True,
    "compileBitcode": False,
    "manageAppVersionAndBuildNumber": False,
}
with open("ExportOptions.plist", "wb") as f:
    plistlib.dump(datos, f)
print("   ExportOptions: %s" % datos["method"])
PY

xcodebuild \
  -project PhotoAIStudio.xcodeproj \
  -scheme PhotoAIStudio \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -archivePath build/PhotoAIStudio.xcarchive \
  DEVELOPMENT_TEAM="$PROFILE_TEAM" \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="$IDENTIDAD" \
  PROVISIONING_PROFILE_SPECIFIER="$PROFILE_NAME" \
  archive

rm -rf build/ipa
xcodebuild \
  -exportArchive \
  -archivePath build/PhotoAIStudio.xcarchive \
  -exportPath build/ipa \
  -exportOptionsPlist ExportOptions.plist

IPA="$(ls build/ipa/*.ipa | head -1)"
echo "   IPA: $IPA"

echo "→ 6/6 · Página de instalación"
REAL="$BUNDLE_ID"
INFOPLIST="build/PhotoAIStudio.xcarchive/Products/Applications/PhotoAIStudio.app/Info.plist"
if [ -f "$INFOPLIST" ]; then
  REAL="$(plutil -extract CFBundleIdentifier raw -o - "$INFOPLIST" 2>/dev/null || echo "$BUNDLE_ID")"
fi

rm -rf build/site
mkdir -p build/site
mv "$IPA" build/site/PhotoAIStudio.ipa

BASE="$BASE" REAL="$REAL" python3 - <<'PY'
import os, plistlib
base = os.environ["BASE"].rstrip("/")
manifest = {
    "items": [{
        "assets": [{"kind": "software-package", "url": base + "/PhotoAIStudio.ipa"}],
        "metadata": {
            "bundle-identifier": os.environ["REAL"],
            "bundle-version": "1.0",
            "kind": "software",
            "title": "Photo AI Studio",
        },
    }]
}
with open("build/site/manifest.plist", "wb") as f:
    plistlib.dump(manifest, f)

html = """<!doctype html>
<html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Photo AI Studio · instalar</title>
<style>
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;
background:#faf6f0;color:#2b241c;font-family:-apple-system,Helvetica,Arial,sans-serif}
main{text-align:center;padding:32px;max-width:520px}
h1{font-size:29px;font-weight:300;letter-spacing:1px;margin:0 0 10px}
.r{width:56px;height:1px;background:#c8b39a;margin:0 auto 22px}
p{font-size:14px;color:#6e6157;line-height:1.6;margin:0 0 26px}
a{display:inline-block;background:#2b241c;color:#faf6f0;text-decoration:none;padding:17px 38px;
border-radius:999px;font-size:16px}
small{display:block;margin-top:24px;font-size:11px;color:#8a7b6d;line-height:1.7}
</style></head><body><main>
<h1>PHOTO AI STUDIO</h1><div class="r"></div>
<p>Estudio fotográfico personal<br>Instalación directa, sin App Store.</p>
<a id="i" href="#">Instalar</a>
<small>Si el iPhone avisa del desarrollador: Ajustes ▸ General ▸ VPN y gestión de dispositivos ▸ Confiar.</small>
</main><script>
var b=location.href.split('#')[0].split('?')[0].replace(/index\\.html$/,'').replace(/\\/+$/,'');
document.getElementById('i').href='itms-services://?action=download-manifest&url='+encodeURIComponent(b+'/manifest.plist');
</script></body></html>
"""
open("build/site/index.html", "w").write(html)
print("   manifiesto para %s" % os.environ["REAL"])
PY

if [ -n "${GH_TOKEN:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ]; then
  echo "   publicando en gh-pages"
  (
    cd build/site
    git init -q -b gh-pages
    git add -A
    git -c user.name="Photo AI Studio" -c user.email="actions@users.noreply.github.com" \
        commit -qm "Instalación de Photo AI Studio"
    git push -f "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" gh-pages
  )
  # Activamos GitHub Pages en la rama gh-pages si aún no lo está (si ya lo está, se ignora).
  API="https://api.github.com/repos/${GITHUB_REPOSITORY}/pages"
  curl -s -o /dev/null -X POST "$API" \
    -H "Authorization: Bearer ${GH_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    -d '{"source":{"branch":"gh-pages","path":"/"}}' || true
  curl -s -o /dev/null -X PUT "$API" \
    -H "Authorization: Bearer ${GH_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    -d '{"source":{"branch":"gh-pages","path":"/"}}' || true
  echo "   publicado en ${BASE}/ (GitHub tarda un minuto la primera vez)"
else
  echo "   sin GH_TOKEN: los tres archivos quedan en build/site para subirlos a mano"
fi

echo ""
echo "✓ Compilada y firmada."
echo "  Perfil:        $PROFILE_NAME ($PROFILE_TIPO)"
echo "  App:           $REAL"
echo "  Instalación:   ${BASE}/"
echo "  Artefactos:    build/site/index.html · manifest.plist · PhotoAIStudio.ipa"
