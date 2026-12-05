//
//  Models.swift
//  PhotoAIStudio
//
//  Modelo de datos compartido por todos los módulos.
//  Portado desde src/lib/types.ts y src/lib/features.ts del proyecto web.
//

import Foundation
import CoreGraphics

// MARK: - Perfil Maestro

enum TraitGroup: String, Codable, CaseIterable, Identifiable {
    case rostro, ojos, cejas, nariz, labios, piel, cabello, cuerpo, expresion

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rostro: return "Rostro"
        case .ojos: return "Ojos"
        case .cejas: return "Cejas"
        case .nariz: return "Nariz"
        case .labios: return "Labios y boca"
        case .piel: return "Piel"
        case .cabello: return "Cabello"
        case .cuerpo: return "Cuerpo"
        case .expresion: return "Expresión"
        }
    }
}

/// Distinguimos siempre el origen de cada rasgo: medido, deducido o imposible de determinar.
enum TraitSource: String, Codable {
    case observed
    case estimated
    case unknown

    var title: String {
        switch self {
        case .observed: return "Observado"
        case .estimated: return "Estimado por IA"
        case .unknown: return "No determinable"
        }
    }
}

struct Trait: Identifiable, Codable, Hashable {
    var key: String
    var group: TraitGroup
    var label: String
    var value: String
    var source: TraitSource
    var confidence: Double
    var detail: String?
    var editedByUser: Bool

    var id: String { key }

    init(
        key: String,
        group: TraitGroup,
        label: String,
        value: String,
        source: TraitSource,
        confidence: Double,
        detail: String? = nil,
        editedByUser: Bool = false
    ) {
        self.key = key
        self.group = group
        self.label = label
        self.value = value
        self.source = source
        self.confidence = confidence
        self.detail = detail
        self.editedByUser = editedByUser
    }
}

struct MasterProfile: Codable, Hashable {
    var version: Int
    var referenceIDs: [UUID]
    var traits: [Trait]
    var updatedAt: Date
    var confirmedAt: Date?
    var sources: Int
    var note: String

    static func empty() -> MasterProfile {
        MasterProfile(
            version: 1,
            referenceIDs: [],
            traits: MasterProfileService.baselineTraits,
            updatedAt: Date(),
            confirmedAt: nil,
            sources: 0,
            note: ""
        )
    }
}

// MARK: - Cuentas

struct Account: Identifiable, Codable, Hashable {
    var id: UUID
    var email: String
    var name: String
    /// Sal del PBKDF2. El verificador de la contraseña vive en el Llavero, no aquí.
    var salt: Data
    var iterations: Int
    var createdAt: Date
}

// MARK: - Biblioteca

enum PhotoRole: String, Codable {
    case original
    case version
    case reference
}

struct CropRect: Codable, Hashable {
    /// Coordenadas normalizadas (0…1) respecto al original.
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

/// Operaciones del motor de edición. Los rangos coinciden con la app web.
struct EditOps: Codable, Hashable {
    var exposure: Double = 0
    var contrast: Double = 0
    var highlights: Double = 0
    var shadows: Double = 0
    var temperature: Double = 0
    var tint: Double = 0
    var saturation: Double = 0
    var sharpness: Double = 0
    var clarity: Double = 0
    var denoise: Double = 0
    var skinSmooth: Double = 0
    var skinTexture: Double = 50
    var underEye: Double = 0
    var eyeBright: Double = 0
    var vignette: Double = 0
    var grain: Double = 0
    var upscale: Double = 1
    var crop: CropRect? = nil
    var rotation: Int = 0

    init() {}

    // Decodificación tolerante: los ajustes nuevos no rompen proyectos antiguos.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value(_ key: CodingKeys, _ fallback: Double) -> Double {
            if let decoded = try? c.decodeIfPresent(Double.self, forKey: key), let number = decoded {
                return number
            }
            return fallback
        }
        exposure = value(.exposure, 0)
        contrast = value(.contrast, 0)
        highlights = value(.highlights, 0)
        shadows = value(.shadows, 0)
        temperature = value(.temperature, 0)
        tint = value(.tint, 0)
        saturation = value(.saturation, 0)
        sharpness = value(.sharpness, 0)
        clarity = value(.clarity, 0)
        denoise = value(.denoise, 0)
        skinSmooth = value(.skinSmooth, 0)
        skinTexture = value(.skinTexture, 50)
        underEye = value(.underEye, 0)
        eyeBright = value(.eyeBright, 0)
        vignette = value(.vignette, 0)
        grain = value(.grain, 0)
        upscale = value(.upscale, 1)
        crop = try c.decodeIfPresent(CropRect.self, forKey: .crop)
        if let decoded = try? c.decodeIfPresent(Int.self, forKey: .rotation), let number = decoded {
            rotation = number
        } else {
            rotation = 0
        }
    }

    var isNeutral: Bool {
        [exposure, contrast, highlights, shadows, temperature, tint, saturation,
         sharpness, clarity, denoise, skinSmooth, underEye, eyeBright, vignette, grain]
            .allSatisfy { abs($0) < 0.5 } && crop == nil && upscale <= 1.01 && rotation == 0
    }

    var needsFace: Bool { skinSmooth > 0 || underEye > 0 || eyeBright > 0 }
}

struct PhotoAsset: Identifiable, Codable, Hashable {
    var id: UUID
    var projectID: UUID?
    var role: PhotoRole
    var parentID: UUID?
    var rootID: UUID
    /// Ruta relativa dentro de la carpeta privada de la cuenta.
    var fileName: String
    var thumbName: String
    var width: Int
    var height: Int
    var createdAt: Date
    var title: String
    var favorite: Bool
    var module: String
    var ops: EditOps?
    var profileVersion: Int?
    var engine: String
    var notices: [String]
    var faceCount: Int
    var durationMS: Int

    var isOriginal: Bool { role == .original }
}

struct Project: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var coverID: UUID?

    init(id: UUID = UUID(), name: String, createdAt: Date = Date(), updatedAt: Date = Date(), coverID: UUID? = nil) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.coverID = coverID
    }
}

// MARK: - Catálogo honesto de módulos

enum FeatureStatus: String {
    case ready
    case partial
    case provider
    case pending
    case blocked

    var title: String {
        switch self {
        case .ready: return "Implementada y probada"
        case .partial: return "Implementada parcialmente"
        case .provider: return "Pendiente de proveedor externo"
        case .pending: return "Pendiente de integrar modelo"
        case .blocked: return "Bloqueada por limitación técnica"
        }
    }

    var shortTitle: String {
        switch self {
        case .ready: return "lista"
        case .partial: return "parcial"
        case .provider: return "proveedor"
        case .pending: return "pendiente"
        case .blocked: return "bloqueada"
        }
    }
}

struct FeatureModule: Identifiable {
    var id: String
    var name: String
    var tagline: String
    var symbol: String
    var status: FeatureStatus
    var works: [String]
    var missing: String?
    var needsProvider: String?
}

enum ModuleCatalog {
    static let all: [FeatureModule] = [
        FeatureModule(
            id: "edicion",
            name: "Edición profesional",
            tagline: "Luz, color y acabado editorial con control real píxel a píxel.",
            symbol: "slider.horizontal.3",
            status: .ready,
            works: [
                "Exposición, contraste, altas luces y sombras",
                "Temperatura, matiz y saturación",
                "Nitidez, claridad y reducción de ruido",
                "Viñeteado y grano"
            ],
            missing: nil,
            needsProvider: nil
        ),
        FeatureModule(
            id: "piel",
            name: "Piel y belleza",
            tagline: "Retoque natural con máscara facial: sin efecto plástico.",
            symbol: "drop",
            status: .ready,
            works: [
                "Suavizado limitado a la piel detectada por Vision",
                "Conservación de textura con control de detalle",
                "Aclarado de ojeras y luz facial",
                "Intensidad ajustable por separado"
            ],
            missing: "El análisis de imperfecciones una a una llegará con un modelo de segmentación dedicado.",
            needsProvider: nil
        ),
        FeatureModule(
            id: "rescate",
            name: "Rescate inteligente",
            tagline: "Recupera nitidez, detalle y resolución de fotos dañadas o borrosas.",
            symbol: "wand.and.stars",
            status: .partial,
            works: [
                "Reducción de ruido y recuperación de nitidez reales",
                "Microdetalle y contraste de medios tonos",
                "Ampliación ×2 con Lanczos",
                "Dos tandas de 12 alternativas (24 resultados)"
            ],
            missing: nil,
            needsProvider: "La reconstrucción facial generativa por referencias necesita un modelo de difusión que no corre en el iPhone. Sin proveedor externo autorizado no se genera ningún rostro."
        ),
        FeatureModule(
            id: "rostro",
            name: "Rostro y expresiones",
            tagline: "Mirada, ojeras y luz del rostro dentro de tus propios rasgos.",
            symbol: "face.smiling",
            status: .partial,
            works: [
                "Brillo y definición de la mirada",
                "Aclarado de ojeras",
                "Iluminación facial local"
            ],
            missing: nil,
            needsProvider: "Cambiar sonrisa, mirada o anatomía requiere un modelo generativo con tus referencias. No está activado y no se simula."
        ),
        FeatureModule(
            id: "cabello",
            name: "Cabello",
            tagline: "Color, matiz, volumen y peinado conservando rostro y fondo.",
            symbol: "wind",
            status: .provider,
            works: [],
            missing: nil,
            needsProvider: "El cambio de peinado o de color realista necesita segmentación de cabello y generación con GPU. No se inventa el resultado."
        ),
        FeatureModule(
            id: "cuerpo",
            name: "Cuerpo y anatomía",
            tagline: "Proporciones y silueta respetando ropa y entorno.",
            symbol: "figure.stand",
            status: .provider,
            works: [],
            missing: nil,
            needsProvider: "Requiere un modelo de pose y reconstrucción corporal. No disponible en local."
        ),
        FeatureModule(
            id: "vestuario",
            name: "Vestuario",
            tagline: "Sustitución de ropa adaptada a postura y perspectiva.",
            symbol: "tshirt",
            status: .provider,
            works: [],
            missing: nil,
            needsProvider: "El cambio de prendas es generación con control de pose: necesita proveedor externo autorizado."
        ),
        FeatureModule(
            id: "encuadre",
            name: "Encuadre y composición",
            tagline: "Recorte, giro y ampliación de la imagen.",
            symbol: "crop",
            status: .partial,
            works: [
                "Recorte libre o con proporciones",
                "Giro de 90°",
                "Ampliación de imagen"
            ],
            missing: nil,
            needsProvider: "La extensión generativa, el clonado y la eliminación de objetos necesitan un modelo de inpainting."
        ),
        FeatureModule(
            id: "biblioteca",
            name: "Biblioteca y proyectos",
            tagline: "Originales protegidos, versiones, favoritos e historial.",
            symbol: "photo.on.rectangle.angled",
            status: .ready,
            works: [
                "Cada resultado se guarda como versión nueva",
                "Historial completo por fotografía",
                "Favoritos, proyectos y comparación antes/después",
                "Exportación y borrado selectivo"
            ],
            missing: nil,
            needsProvider: nil
        ),
        FeatureModule(
            id: "asistente",
            name: "Asistente IA",
            tagline: "Instrucciones en lenguaje natural convertidas en operaciones reales.",
            symbol: "sparkles",
            status: .partial,
            works: [
                "Interpreta la petición y muestra el plan antes de aplicar",
                "Ejecuta operaciones locales sobre las zonas nombradas",
                "Avisa de lo que requiere proveedor externo o coste"
            ],
            missing: nil,
            needsProvider: "Las órdenes generativas se marcan como no disponibles en vez de fingir un resultado."
        ),
        FeatureModule(
            id: "perfil",
            name: "Perfil Maestro",
            tagline: "El núcleo: identidad visual persistente y compartida por todos los módulos.",
            symbol: "person.crop.circle",
            status: .ready,
            works: [
                "Varias referencias por perfil con análisis local (Vision)",
                "Rasgos como observado, estimado o no determinable",
                "Revisión, corrección manual y confirmación",
                "Versión del perfil guardada en cada resultado"
            ],
            missing: "El reconocimiento de identidad generativo a partir de las referencias necesita proveedor externo.",
            needsProvider: nil
        )
    ]

    static func module(_ id: String) -> FeatureModule? {
        all.first { $0.id == id }
    }
}

// MARK: - Registro de modelos

struct ModelEntry: Identifiable {
    var id: String { name }
    var name: String
    var purpose: String
    var license: String
    var size: String
    var runsOnDevice: Bool
}

enum ModelRegistry {
    static let entries: [ModelEntry] = [
        ModelEntry(
            name: "Vision · VNDetectFaceLandmarks",
            purpose: "Malla facial para análisis de rasgos y máscaras de piel",
            license: "Apple SDK (uso en apps propias)",
            size: "Sistema",
            runsOnDevice: true
        ),
        ModelEntry(
            name: "Core Image",
            purpose: "Ajustes de luz, color, nitidez, máscaras y recorte",
            license: "Apple SDK",
            size: "Sistema",
            runsOnDevice: true
        ),
        ModelEntry(
            name: "Modelo generativo de identidad",
            purpose: "Reconstrucción facial por referencias, peinado, ropa",
            license: "Sin licencia resuelta",
            size: "No incluido",
            runsOnDevice: false
        )
    ]
}
