#!/usr/bin/env python3
"""
ci/detect_signing.py · Photo AI Studio

Lee uno o varios perfiles de aprovisionamiento ya decodificados (plist) y decide,
sin intervención humana:

  · qué tipo de perfil es (empresa, ad hoc, desarrollo, tienda),
  · con qué identificador hay que compilar para que la firma encaje,
  · con qué método hay que exportar la IPA,
  · qué certificados (huella SHA-1) hay que buscar en el llavero.

La lógica es la misma para un certificado propio y para uno compartido: manda el
perfil, no el nombre comercial del servicio que lo vende.

Uso:
    python3 ci/detect_signing.py --dir /ruta/a/perfiles --bundle com.x.app --shell
    python3 ci/detect_signing.py --dir ... --bundle ... --json
"""

import argparse
import datetime
import hashlib
import json
import os
import plistlib
import shlex
import sys

METODOS = {
    "enterprise": "enterprise",
    "adhoc": "ad-hoc",
    "development": "development",
    "store": "app-store",
}

ETIQUETAS = {
    "enterprise": "Empresa / In-House (cualquier dispositivo)",
    "adhoc": "Ad Hoc (solo los UDIDs del perfil)",
    "development": "Desarrollo (solo los UDIDs del perfil)",
    "store": "Sin dispositivos (no instala directamente)",
}


def cargar(ruta):
    try:
        with open(ruta, "rb") as f:
            datos = plistlib.load(f)
        return datos if isinstance(datos, dict) else None
    except Exception:
        return None


def tipo_perfil(p):
    if p.get("ProvisionsAllDevices") is True:
        return "enterprise"
    dispositivos = p.get("ProvisionedDevices") or []
    ent = p.get("Entitlements") or {}
    if dispositivos and ent.get("get-task-allow") is True:
        return "development"
    if dispositivos:
        return "adhoc"
    return "store"


def app_id(p):
    ent = p.get("Entitlements") or {}
    return str(ent.get("application-identifier") or "")


def sin_equipo(appid):
    return appid.split(".", 1)[1] if "." in appid else appid


def elegir_identificador(patron, preferido):
    patron = sin_equipo(patron)
    if patron in ("", "*"):
        return preferido, "comodín universal"
    if patron.endswith("*"):
        base = patron[:-1]
        if preferido.startswith(base):
            return preferido, "comodín %s (encaja tal cual)" % patron
        sufijo = preferido.rsplit(".", 1)[-1] if "." in preferido else "app"
        return base + sufijo, "comodín %s (identificador derivado)" % patron
    return patron, "identificador explícito del perfil"


def caducidad(p):
    valor = p.get("ExpirationDate")
    if isinstance(valor, datetime.datetime):
        if valor.tzinfo is None:
            valor = valor.replace(tzinfo=datetime.timezone.utc)
        dias = (valor - datetime.datetime.now(datetime.timezone.utc)).days
        return valor.strftime("%Y-%m-%d"), dias
    return "desconocida", None


def huellas(p):
    salida = []
    for certificado in p.get("DeveloperCertificates") or []:
        if isinstance(certificado, bytes):
            salida.append(hashlib.sha1(certificado).hexdigest().upper())
    return salida


def puntuar(candidato, preferido, ahora):
    """Menor es mejor. Prefiere lo que encaja, no caducado y de empresa."""
    puntos = 0
    patron = sin_equipo(candidato["app_id"])
    if patron == sin_equipo(preferido):
        puntos -= 100
    elif patron in ("*", "") or (patron.endswith("*") and preferido.startswith(patron[:-1])):
        puntos -= 50
    else:
        puntos += 40
    if candidato["dias"] is not None:
        if candidato["dias"] < 0:
            puntos += 200
        elif candidato["dias"] < 30:
            puntos += 5
    puntos += {"enterprise": 0, "adhoc": 10, "development": 20, "store": 30}[candidato["tipo"]]
    return puntos


def analizar(directorio, preferido, nombre_forzado=None):
    archivos = []
    for raiz, _, ficheros in os.walk(directorio):
        for fichero in sorted(ficheros):
            if fichero.endswith(".mobileprovision") or fichero.endswith(".plist"):
                archivos.append(os.path.join(raiz, fichero))

    candidatos = []
    for ruta in archivos:
        p = cargar(ruta)
        if not p or "Entitlements" not in p:
            continue
        if nombre_forzado and str(p.get("Name", "")) != nombre_forzado:
            continue
        tipo = tipo_perfil(p)
        fecha, dias = caducidad(p)
        candidatos.append({
            "ruta": ruta,
            "nombre": str(p.get("Name") or os.path.basename(ruta)),
            "equipo": (p.get("TeamIdentifier") or ["—"])[0],
            "app_id": app_id(p),
            "tipo": tipo,
            "etiqueta": ETIQUETAS[tipo],
            "caduca": fecha,
            "dias": dias,
            "dispositivos": len(p.get("ProvisionedDevices") or []),
            "huellas": huellas(p),
        })

    if not candidatos:
        return {"ok": False, "error": "No se encontró ningún perfil de aprovisionamiento válido."}

    for c in candidatos:
        c["puntos"] = puntuar(c, preferido, datetime.datetime.now(datetime.timezone.utc))
    candidatos.sort(key=lambda c: c["puntos"])
    elegido = candidatos[0]

    identificador, motivo = elegir_identificador(elegido["app_id"], preferido)
    avisos = []
    if elegido["dias"] is not None and elegido["dias"] < 0:
        avisos.append("El perfil está caducado: la compilación fallará al firmar.")
    elif elegido["dias"] is not None and elegido["dias"] < 30:
        avisos.append("El perfil caduca en %d días: la app dejará de abrirse después." % elegido["dias"])
    if elegido["tipo"] == "store":
        avisos.append("Este perfil no autoriza ningún dispositivo: no se podrá instalar directamente.")
    if identificador != preferido:
        avisos.append(
            "Se compilará con el identificador %s en lugar de %s, para que encaje con el perfil."
            % (identificador, preferido)
        )

    return {
        "ok": True,
        "identificador": identificador,
        "identificador_preferido": preferido,
        "motivo_identificador": motivo,
        "metodo": METODOS[elegido["tipo"]],
        "tipo": elegido["tipo"],
        "etiqueta": elegido["etiqueta"],
        "perfil": elegido["ruta"],
        "nombre_perfil": elegido["nombre"],
        "equipo": elegido["equipo"],
        "caduca": elegido["caduca"],
        "dias": elegido["dias"],
        "dispositivos": elegido["dispositivos"],
        "huellas": elegido["huellas"],
        "avisos": avisos,
        "todos": candidatos,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True, help="carpeta con perfiles .mobileprovision ya decodificados a plist")
    ap.add_argument("--bundle", required=True, help="identificador preferido de la app")
    ap.add_argument("--nombre", default=os.environ.get("PROFILE_SPECIFIER") or None)
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--shell", action="store_true")
    args = ap.parse_args()

    resultado = analizar(args.dir, args.bundle, args.nombre)

    if args.json:
        print(json.dumps(resultado, indent=2, ensure_ascii=False))
        return 0 if resultado.get("ok") else 1

    if args.shell:
        if not resultado.get("ok"):
            print("DETECT_OK=0")
            print("DETECT_ERROR=%s" % shlex.quote(resultado.get("error", "desconocido")))
            return 1
        pares = {
            "DETECT_OK": "1",
            "BUNDLE_ID": resultado["identificador"],
            "EXPORT_METHOD": resultado["metodo"],
            "PROFILE_TIPO": resultado["tipo"],
            "PROFILE_PATH": resultado["perfil"],
            "PROFILE_NAME": resultado["nombre_perfil"],
            "PROFILE_TEAM": resultado["equipo"],
            "PROFILE_DIAS": "" if resultado["dias"] is None else str(resultado["dias"]),
            "CERT_SHA1": " ".join(resultado["huellas"]),
        }
        for clave, valor in pares.items():
            print("%s=%s" % (clave, shlex.quote(valor)))
        for aviso in resultado["avisos"]:
            # stderr: no contamina el eval
            print("aviso: " + aviso, file=sys.stderr)
        return 0

    print("Perfil: %s" % resultado.get("nombre_perfil", "—"))
    print("Tipo:   %s" % resultado.get("etiqueta", "—"))
    print("Bundle: %s" % resultado.get("identificador", "—"))
    print("Método: %s" % resultado.get("metodo", "—"))
    for aviso in resultado.get("avisos", []):
        print("Aviso:  %s" % aviso)
    return 0 if resultado.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main())
