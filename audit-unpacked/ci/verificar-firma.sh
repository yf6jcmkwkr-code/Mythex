#!/bin/bash
#
# ci/verificar-firma.sh · Photo AI Studio
#
# Comprueba la firma SIN COMPILAR y SIN MAC: funciona en Linux con openssl.
# Responde, en unos segundos, a las preguntas que dejan un build en pérdidas:
#
#   · ¿el perfil se puede leer y de qué tipo es?
#   · ¿con qué identificador hay que compilar para que encaje?
#   · ¿el .p12 se abre con la contraseña que diste?
#   · ¿el certificado del .p12 es EL MISMO que autoriza el perfil?
#   · ¿se podrá instalar en el iPhone: en cualquiera o solo en los UDIDs listados?
#   · ¿cuánto le queda de vida?
#
# Variables:
#   PROFILE_B64 / PROFILE_FILE   perfil .mobileprovision (base64 o ruta)
#   CERT_B64    / CERT_FILE      certificado .p12 (base64 o ruta)
#   P12_PASSWORD                 contraseña del .p12
#   BUNDLE_ID                    identificador preferido
#

set -uo pipefail

PREFERIDO="${BUNDLE_ID:-com.yf6jcmkwkr-code.photoaistudio}"
TRABAJO="$(mktemp -d)"
PERFILES="$TRABAJO/perfiles"
mkdir -p "$PERFILES"

fallos=0
avisos=0

ok()    { printf '  \033[32m✓\033[0m %s\n' "$1"; }
mal()   { printf '  \033[31m✗\033[0m %s\n' "$1"; fallos=$((fallos + 1)); }
ojo()   { printf '  \033[33m!\033[0m %s\n' "$1"; avisos=$((avisos + 1)); }
linea() { printf '\n\033[1m%s\033[0m\n' "$1"; }

linea "1 · Perfil de aprovisionamiento"

PERFIL="${PROFILE_FILE:-}"
if [ -z "$PERFIL" ] && [ -n "${PROFILE_B64:-}" ]; then
  PERFIL="$TRABAJO/perfil.mobileprovision"
  python3 -c "import base64,os,pathlib; pathlib.Path('$PERFIL').write_bytes(base64.b64decode(os.environ['PROFILE_B64']))" || {
    mal "PROFILE_B64 no es base64 válido"; exit 1; }
fi

if [ -z "$PERFIL" ] || [ ! -f "$PERFIL" ]; then
  mal "No hay perfil: define PROFILE_B64 o PROFILE_FILE"
  exit 1
fi

if ! openssl cms -verify -noverify -inform DER -in "$PERFIL" -out "$PERFILES/perfil.plist" >/dev/null 2>&1; then
  mal "El archivo no es un .mobileprovision válido (no se pudo abrir el envoltorio)"
  exit 1
fi
ok "El perfil se abre correctamente"

DICTAMEN="$TRABAJO/dictamen.json"
if ! python3 ci/detect_signing.py --dir "$PERFILES" --bundle "$PREFERIDO" --json > "$DICTAMEN"; then
  cat "$DICTAMEN"
  mal "El perfil no es utilizable para esta app"
  exit 1
fi

python3 - "$DICTAMEN" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
print("  Nombre:        %s" % d["nombre_perfil"])
print("  Tipo:          %s" % d["etiqueta"])
print("  Equipo:        %s" % d["equipo"])
print("  Identificador: %s  (%s)" % (d["identificador"], d["motivo_identificador"]))
print("  Compilará:     %s  →  método %s" % (d["identificador"], d["metodo"]))
print("  Caduca:        %s  (%s días)" % (d["caduca"], d["dias"]))
print("  Dispositivos:  %s" % (d["dispositivos"] if d["tipo"] != "enterprise" else "cualquiera (perfil de empresa)"))
PY

python3 - "$DICTAMEN" "$PREFERIDO" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
preferido = sys.argv[2]
for aviso in d["avisos"]:
    print("  ! %s" % aviso)
if d["tipo"] == "enterprise":
    print("  ✓ Se podrá instalar en tu iPhone sin registrar el UDID.")
elif d["tipo"] in ("adhoc", "development"):
    print("  ! Se instalará solo si el UDID de tu iPhone está entre esos %d dispositivos." % d["dispositivos"])
else:
    print("  ✗ Este perfil no autoriza ningún dispositivo.")
dias = d["dias"]
print(("  ✓ Le quedan %s días." % dias) if dias and dias > 30 else ("  ! Le quedan %s días." % dias))
if d["identificador"] != preferido:
    print("  ! El identificador de la app cambiará a %s." % d["identificador"])
PY

linea "2 · Certificado (.p12)"

CERT="${CERT_FILE:-}"
if [ -z "$CERT" ] && [ -n "${CERT_B64:-}" ]; then
  CERT="$TRABAJO/certificado.p12"
  python3 -c "import base64,os,pathlib; pathlib.Path('$CERT').write_bytes(base64.b64decode(os.environ['CERT_B64']))" || {
    mal "CERT_B64 no es base64 válido"; CERT=""; }
fi

if [ -z "$CERT" ] || [ ! -f "$CERT" ]; then
  ojo "Sin .p12: se comprueba solo el perfil. Define CERT_B64 para la comprobación completa."
else
  if [ -z "${P12_PASSWORD:-}" ]; then
    mal "Falta P12_PASSWORD para abrir el .p12"
  else
    extraer() { openssl pkcs12 "$@" -in "$CERT" -passin "pass:$P12_PASSWORD" 2>/dev/null; }
    PEM="$(extraer -clcerts -nokeys)" || PEM=""
    if [ -z "$PEM" ]; then
      PEM="$(extraer -legacy -clcerts -nokeys)" || PEM=""
    fi
    if [ -z "$PEM" ]; then
      mal "El .p12 no se abre: contraseña incorrecta o archivo dañado"
    else
      ok "El .p12 se abre con la contraseña dada"
      echo "$PEM" | openssl x509 -noout -subject -enddate 2>/dev/null | sed 's/^/    /'

      CLAVE="$(extraer -nocerts -nodes)" || CLAVE=""
      if [ -z "$CLAVE" ]; then
        CLAVE="$(extraer -legacy -nocerts -nodes)" || CLAVE=""
      fi
      if [ -n "$CLAVE" ]; then ok "Incluye la clave privada (necesaria para firmar)"; else mal "No incluye la clave privada: no se puede firmar con él"; fi

      SHA_P12="$(echo "$PEM" | openssl x509 -outform DER 2>/dev/null | openssl dgst -sha1 -r 2>/dev/null | awk '{print toupper($1)}')"
      SHA_PERFIL="$(python3 -c "import json,sys; d=json.load(open('$DICTAMEN')); print(d['huellas'][0] if d['huellas'] else '')")"
      if [ -n "$SHA_P12" ] && [ "$SHA_P12" = "$SHA_PERFIL" ]; then
        ok "El certificado del .p12 es EL MISMO que autoriza el perfil"
      elif [ -n "$SHA_PERFIL" ]; then
        mal "El certificado del .p12 NO es el que autoriza el perfil (huellas distintas)"
        printf '    perfil: %s\n    .p12:   %s\n' "$SHA_PERFIL" "$SHA_P12"
      else
        ojo "El perfil no declara certificados: no se puede comparar"
      fi
    fi
  fi
fi

linea "Resultado"
if [ "$fallos" -gt 0 ]; then
  printf '  \033[31m✗ %d problema(s) que impedirían firmar o instalar.\033[0m\n' "$fallos"
  exit 1
fi
if [ "$avisos" -gt 0 ]; then
  printf '  \033[33m✓ Sin problemas de firma. %d aviso(s) a tener en cuenta.\033[0m\n' "$avisos"
  exit 0
fi
printf '  \033[32m✓ Todo en orden: el perfil, el certificado y el identificador encajan.\033[0m\n'
