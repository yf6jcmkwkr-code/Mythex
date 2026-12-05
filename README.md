# Photo AI Studio

Aplicación nativa para iPhone (Swift + SwiftUI) con Perfil Maestro privado, guardado en el propio teléfono.

El código no está suelto en el repositorio: viaja empaquetado en `photo-ai-studio-sources.b64`, y los
workflows lo reconstruyen antes de compilar. Así se puede subir el proyecto entero desde un iPhone,
sin carpetas.

## Workflows

- `.github/workflows/verificar-firma.yml` — comprueba el certificado y el perfil en unos 30 segundos,
  sin macOS y sin gastar minutos de compilación. Dice el tipo de perfil, con qué identificador hay que
  compilar y si el `.p12` corresponde al perfil.
- `.github/workflows/ios-ota.yml` — compila, firma con el certificado indicado y publica la página de
  instalación en la rama `gh-pages`.

## Secretos necesarios

| Secreto | Qué es |
|---|---|
| `BUILD_CERTIFICATE_BASE64` | certificado `.p12` en base64 |
| `P12_PASSWORD` | contraseña del `.p12` |
| `PROVISIONING_PROFILE_BASE64` | perfil `.mobileprovision` en base64 |
| `BUNDLE_ID` (opcional) | identificador preferido |
| `PROFILE_SPECIFIER` (opcional) | nombre exacto del perfil, si hay varios |

## Alternativa

`codemagic.yaml` hace la misma compilación desde Codemagic, con las mismas variables.
