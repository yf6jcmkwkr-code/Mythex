//
//  InstructionParser.swift
//  PhotoAIStudio
//
//  Interpretación local de instrucciones en lenguaje natural.
//  Portado desde src/lib/assistant.ts: las mismas reglas, sin enviar nada a Internet.
//

import Foundation

struct AssistantStep: Identifiable {
    var id: String { title }
    var title: String
    var detail: String
}

struct AssistantPlan {
    var ops: EditOps
    var steps: [AssistantStep]
    var warnings: [String]
    var needsProvider: String?
    var usesProfile: Bool
    var summary: String

    var hasOperations: Bool { !steps.isEmpty }
}

enum InstructionParser {
    private struct Rule {
        var keywords: [String]
        var reason: String
    }

    private static let generativeRules: [Rule] = [
        Rule(keywords: ["sonrisa", "sonrie", "sonreir", "dientes"],
             reason: "Cambiar la sonrisa exige un modelo generativo con tus referencias: requiere proveedor externo autorizado."),
        Rule(keywords: ["peinado", "corte", "melena", "flequillo", "recogido"],
             reason: "Cambiar el peinado necesita generación de imagen: requiere proveedor externo autorizado."),
        Rule(keywords: ["tinte", "pelo", "cabello", "morena", "rubia", "pelirroja"],
             reason: "El cambio de color de cabello realista necesita segmentación y generación: proveedor externo."),
        Rule(keywords: ["ropa", "vestido", "vestuario", "camisa", "traje"],
             reason: "Sustituir prendas es generación con control de pose: requiere proveedor externo autorizado."),
        Rule(keywords: ["cuerpo", "silueta", "cintura", "brazos", "piernas", "anatomia"],
             reason: "Modificar la anatomía corporal necesita un modelo de reconstrucción: proveedor externo."),
        Rule(keywords: ["mirada", "parpado", "iris"],
             reason: "Redirigir la mirada de forma generativa requiere proveedor externo; el brillo y la definición sí se aplican ahora."),
        Rule(keywords: ["identidad", "reconstr", "recupera mi cara", "rostro real"],
             reason: "La reconstrucción de identidad por referencias necesita un modelo de difusión externo.")
    ]

    static func interpret(_ text: String, hasProfile: Bool) -> AssistantPlan {
        let source = normalize(text)
        var ops = EditOps()
        var steps: [AssistantStep] = []
        var warnings: [String] = []
        var usesProfile = false

        func has(_ keywords: String...) -> Bool {
            keywords.contains { source.contains($0) }
        }

        var needsProvider: String?
        for rule in generativeRules {
            if rule.keywords.contains(where: { source.contains($0) }) {
                needsProvider = rule.reason
                break
            }
        }

        if has("ojera") {
            ops.underEye = 45
            steps.append(AssistantStep(title: "Ojeras atenuadas",
                                       detail: "Aclarado suave solo en la zona bajo los ojos detectada por Vision."))
        }
        if has("ojo", "mirada", "iris") {
            ops.eyeBright = 38
            steps.append(AssistantStep(title: "Mirada recuperada",
                                       detail: "Brillo y contraste en el área de los ojos, sin reemplazar ningún rasgo."))
        }
        if has("piel", "poro", "imperfecc", "suaviz", "tersura") {
            ops.skinSmooth = 48
            ops.skinTexture = 65
            steps.append(AssistantStep(title: "Piel suavizada",
                                       detail: "Suavizado limitado a la máscara de piel y conservando la textura."))
        }
        if has("arruga", "linea de expresion", "lineas") {
            ops.skinSmooth = max(ops.skinSmooth, 28)
            steps.append(AssistantStep(title: "Líneas de expresión suavizadas",
                                       detail: "Atenuación moderada dentro de la máscara de piel."))
        }
        if has("nitidez", "nitida", "borros", "desenfoc", "perdida", "vieja", "rescate", "antigua") {
            ops.sharpness = 38
            ops.clarity = 28
            steps.append(AssistantStep(title: "Nitidez y microdetalle",
                                       detail: "Máscara de enfoque y contraste de medios tonos."))
        }
        if has("ruido", "granulosa", "ruidosa") {
            ops.denoise = 42
            steps.append(AssistantStep(title: "Ruido reducido",
                                       detail: "Suavizado de baja amplitud que conserva los bordes."))
        }
        if has("amplia", "resolucion", "pequena", "pequeno") {
            ops.upscale = 2
            steps.append(AssistantStep(title: "Imagen ampliada ×2",
                                       detail: "Remuestreo Lanczos; no inventa detalle que no existe."))
        }
        if has("oscura", "aclara", "aclarar", "luz", "ilumina", "brillo") {
            ops.exposure = 16
            ops.highlights = 12
            steps.append(AssistantStep(title: "Luz levantada",
                                       detail: "Exposición +0,16 EV con recuperación de altas luces."))
        }
        if has("contraste", "profundidad", "editorial") {
            ops.contrast = 18
            steps.append(AssistantStep(title: "Contraste editorial",
                                       detail: "Curva de contraste moderada en torno al punto medio."))
        }
        if has("sombra") {
            ops.shadows = 22
            steps.append(AssistantStep(title: "Sombras abiertas",
                                       detail: "Recuperación de detalle en las zonas oscuras."))
        }
        if has("calid", "dorad", "atardecer") {
            ops.temperature = 16
            steps.append(AssistantStep(title: "Temperatura cálida",
                                       detail: "Desplazamiento de balance hacia ámbar."))
        }
        if has("frio", "azul", "fria") {
            ops.temperature = -16
            steps.append(AssistantStep(title: "Temperatura fría",
                                       detail: "Desplazamiento de balance hacia azul."))
        }
        if has("blanco y negro", "monocromo", "byn") {
            ops.saturation = -100
            steps.append(AssistantStep(title: "Blanco y negro",
                                       detail: "Eliminación total de saturación."))
        } else if has("satua", "vivo", "vivos", "color") {
            ops.saturation = 18
            steps.append(AssistantStep(title: "Color avivado",
                                       detail: "Saturación moderada preservando tonos de piel."))
        }
        if has("vineta", "borde") {
            ops.vignette = 26
            steps.append(AssistantStep(title: "Viñeteado suave",
                                       detail: "Oscurecimiento progresivo de las esquinas."))
        }
        if has("grano", "analogic", "pelicula") {
            ops.grain = 16
            steps.append(AssistantStep(title: "Grano fotográfico",
                                       detail: "Grano monocromo fino sobre toda la imagen."))
        }
        if has("perfil", "identidad", "mi cara", "mi rostro", "mis rasgos") {
            usesProfile = true
            warnings.append(hasProfile
                ? "Se usará tu Perfil Maestro como referencia: sus rasgos condicionan las zonas de piel, ojos y ojeras."
                : "No hay un Perfil Maestro con referencias todavía: las operaciones se aplican sin guía de identidad.")
        }
        if has("no cambies", "nada mas", "sin tocar", "solo", "unicamente") {
            warnings.append("Solo se ejecutan las operaciones listadas; el resto de la imagen se mantiene intacto.")
        }
        if has("recorta", "encuadre", "gira") {
            warnings.append("El recorte y el giro se hacen en el módulo Encuadre; aquí no se modifica el encuadre.")
        }
        if steps.isEmpty && needsProvider == nil {
            warnings.append("No he reconocido una operación concreta. Prueba con «recupera la nitidez», «aclara un poco la luz» o «suaviza la piel sin tocar el resto».")
        }

        let summary = steps.isEmpty
            ? "Sin operaciones locales que aplicar."
            : "\(steps.count) \(steps.count == 1 ? "operación" : "operaciones") sobre esta fotografía, guardadas como versión nueva."

        return AssistantPlan(
            ops: ops,
            steps: steps,
            warnings: warnings,
            needsProvider: needsProvider,
            usesProfile: usesProfile,
            summary: summary
        )
    }

    private static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
            .lowercased()
    }
}
