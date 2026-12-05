//
//  MasterProfileService.swift
//  PhotoAIStudio
//
//  Mide rasgos sobre la malla de Vision y combina varias referencias en un único
//  Perfil Maestro. Cada rasgo declara si es observado, estimado o no determinable.
//

import UIKit
import CoreImage

struct ReferenceAnalysis {
    var traits: [Trait]
    var detected: Bool
    var faces: Int
    var quality: Double
}

enum MasterProfileService {
    // MARK: - Punto de partida

    static let baselineTraits: [Trait] = {
        func unknown(_ key: String, _ group: TraitGroup, _ label: String, _ detail: String) -> Trait {
            Trait(key: key, group: group, label: label, value: "No determinable", source: .unknown, confidence: 0, detail: detail)
        }
        return [
            unknown("rostro.forma", .rostro, "Forma del rostro", "Requiere una fotografía frontal nítida."),
            unknown("rostro.proporcion", .rostro, "Proporción alto/ancho", "Requiere una fotografía frontal nítida."),
            unknown("rostro.tercios", .rostro, "Proporción de tercios", "Se estima a partir de la posición de la nariz."),
            unknown("rostro.mandibula", .rostro, "Mandíbula", "Requiere el contorno facial visible."),
            unknown("rostro.menton", .rostro, "Mentón", "Se estima con dificultad desde una sola imagen."),
            unknown("rostro.pomulos", .rostro, "Pómulos", "Se estima a partir de la iluminación."),
            unknown("rostro.simetria", .rostro, "Asimetría natural", "Requiere una fotografía frontal nítida."),
            unknown("ojos.forma", .ojos, "Forma de los ojos", "Requiere primeros planos nítidos."),
            unknown("ojos.separacion", .ojos, "Separación entre ojos", "Requiere una fotografía frontal nítida."),
            unknown("ojos.parpados", .ojos, "Párpados", "Se estima con dificultad."),
            unknown("ojos.color", .ojos, "Color de ojos", "Se estima a partir de los píxeles del iris."),
            unknown("cejas.forma", .cejas, "Forma de las cejas", "Se estima a partir del contorno."),
            unknown("cejas.densidad", .cejas, "Densidad de cejas", "Se estima a partir del contorno."),
            unknown("nariz.ancho", .nariz, "Ancho de la nariz", "Requiere una fotografía frontal nítida."),
            unknown("nariz.dorso", .nariz, "Dorso nasal", "El perfil necesita una vista lateral."),
            unknown("labios.grosor", .labios, "Grosor de los labios", "Requiere una fotografía frontal nítida."),
            unknown("labios.sonrisa", .labios, "Sonrisa", "Se estima por la posición de las comisuras."),
            unknown("piel.tono", .piel, "Tono de piel", "Requiere luz neutra."),
            unknown("piel.subtono", .piel, "Subtono", "Se estima a partir de la temperatura de color."),
            unknown("piel.textura", .piel, "Textura de piel", "Se estima a partir del detalle local."),
            unknown("piel.lineas", .piel, "Líneas de expresión", "Se estiman a partir del detalle local."),
            unknown("cabello.color", .cabello, "Color y matices", "Requiere que el cabello sea visible."),
            unknown("cabello.textura", .cabello, "Textura del cabello", "No se determina con los modelos actuales."),
            unknown("cabello.volumen", .cabello, "Volumen y densidad", "No se determina con los modelos actuales."),
            unknown("cuerpo.proporcion", .cuerpo, "Proporciones", "Requiere una fotografía de cuerpo completo."),
            unknown("cuerpo.silueta", .cuerpo, "Silueta", "Requiere una fotografía de cuerpo completo."),
            unknown("cuerpo.postura", .cuerpo, "Postura", "Requiere una fotografía de cuerpo completo."),
            unknown("expresion.base", .expresion, "Expresión base", "Se estima a partir de la boca.")
        ]
    }()

    // MARK: - Análisis

    static func analyze(image: UIImage) -> ReferenceAnalysis {
        guard let cgImage = PhotoIO.cgImage(image) else {
            return ReferenceAnalysis(traits: baselineTraits, detected: false, faces: 0, quality: 0)
        }
        guard let face = FaceAnalyzer.detect(in: cgImage) else {
            return ReferenceAnalysis(traits: baselineTraits, detected: false, faces: 0, quality: 0)
        }
        let detail = FaceAnalyzer.detailScore(cgImage)
        let quality = min(1, Double(face.boundingBox.width) * 2.4) * (0.55 + detail * 0.45)
        let traits = measure(face: face, cgImage: cgImage, detail: detail, quality: quality)
        return ReferenceAnalysis(traits: traits, detected: true, faces: 1, quality: quality)
    }

    static func merge(_ analyses: [ReferenceAnalysis]) -> [Trait] {
        var merged = baselineTraits
        let valid = analyses.filter { $0.detected }
        guard !valid.isEmpty else { return merged }

        for index in merged.indices {
            let key = merged[index].key
            let candidates = valid.compactMap { analysis in
                analysis.traits.first { $0.key == key && $0.source != .unknown }
            }
            guard !candidates.isEmpty else { continue }

            let grouped = Dictionary(grouping: candidates, by: { $0.value })
            let best = grouped.max { $0.value.count < $1.value.count }
            guard let winner = best?.value.first else { continue }

            let source: TraitSource = candidates.contains(where: { $0.source == .observed }) ? .observed : .estimated
            let average = candidates.reduce(0) { $0 + $1.confidence } / Double(candidates.count)
            let bonus = min(0.25, Double(candidates.count) * 0.06)
            merged[index].value = winner.value
            merged[index].source = source
            merged[index].confidence = max(0.15, min(0.97, average * (0.75 + bonus)))
            merged[index].detail = winner.detail
        }
        return merged
    }

    // MARK: - Medición

    private static func measure(face: FaceGeometry, cgImage: CGImage, detail: Double, quality: Double) -> [Trait] {
        var traits = baselineTraits
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        let faceRect = face.faceRectTopLeft
        let faceWidth = faceRect.width
        let faceHeight = faceRect.height
        let ratio = Double(faceWidth / max(1, faceHeight))
        let ciImage = CIImage(cgImage: cgImage)

        func set(_ key: String, _ value: String, _ source: TraitSource, _ confidence: Double, _ detail: String? = nil) {
            guard let index = traits.firstIndex(where: { $0.key == key }) else { return }
            traits[index].value = value
            traits[index].source = source
            traits[index].confidence = min(0.98, max(0.15, confidence * (0.6 + quality * 0.6)))
            traits[index].detail = detail
        }

        // Forma y proporciones
        let contourRect = boundingRect(face.imagePoints(face.faceContour))
        let jawWidth = contourRect?.width ?? faceWidth * 0.9
        let jawRatio = jawWidth / max(1, faceWidth)

        var shape = "ovalada"
        if ratio > 0.9 { shape = jawRatio > 0.86 ? "cuadrada" : "redonda" }
        else if ratio > 0.8 { shape = jawRatio > 0.9 ? "rectangular" : "redondeada" }
        else if ratio < 0.7 { shape = "alargada" }
        if jawRatio < 0.8 && ratio > 0.8 { shape = "corazón" }

        set("rostro.forma", shape, .observed, 0.72,
            "Ancho \(Int(ratio * 100))% de la altura; mandíbula \(Int(jawRatio * 100))% del ancho de pómulos.")
        set("rostro.proporcion", String(format: "%.2f : 1", ratio), .observed, 0.7,
            "Relación entre el ancho y la altura del rostro detectado.")

        let noseRect = boundingRect(face.imagePoints(face.nose))
        if let noseRect {
            let noseCenter = noseRect.midY
            let upper = (noseCenter - faceRect.minY) / max(1, faceHeight)
            let lower = (faceRect.maxY - noseCenter) / max(1, faceHeight)
            let balanced = abs(upper - lower) < 0.12
            set("rostro.tercios", balanced ? "Tercios equilibrados" : (upper > lower ? "Predominio del tercio superior" : "Predominio del tercio inferior"),
                .estimated, 0.45,
                "Estimado por la altura de la nariz; influye el ángulo de la foto.")
        }
        set("rostro.mandibula", jawRatio > 0.88 ? "ancha, definida" : jawRatio > 0.74 ? "media, suave" : "estrecha",
            .observed, 0.66, "Ancho mandibular \(String(format: "%.2f", jawRatio)) respecto a los pómulos.")
        set("rostro.menton", contourRect != nil ? "redondeado" : "no visible", .estimated, 0.4,
            "Estimado por la curva del contorno inferior.")
        set("rostro.pomulos", ratio > 0.79 ? "prominentes" : "suaves", .estimated, 0.4,
            "Estimado por la silueta; la iluminación puede exagerarlo.")

        let eyeCenters = face.eyeCenters
        let symmetry = abs(abs(eyeCenters.left.x - faceRect.midX) - abs(eyeCenters.right.x - faceRect.midX)) / max(1, faceWidth)
        set("rostro.simetria", symmetry < 0.01 ? "muy simétrico" : symmetry < 0.02 ? "asimetría natural leve" : "asimetría natural marcada",
            .observed, 0.7, "Diferencia entre las distancias de ambos ojos al eje del rostro.")

        // Ojos
        let leftEyePoints = face.imagePoints(face.leftEye)
        let rightEyePoints = face.imagePoints(face.rightEye)
        let eyeWidth = ((boundingRect(leftEyePoints)?.width ?? faceWidth * 0.2) + (boundingRect(rightEyePoints)?.width ?? faceWidth * 0.2)) / 2
        let eyeHeight = ((boundingRect(leftEyePoints)?.height ?? 0) + (boundingRect(rightEyePoints)?.height ?? 0)) / 2
        let eyeAspect = Double(eyeHeight / max(1, eyeWidth))
        let interEye = abs(eyeCenters.left.x - eyeCenters.right.x)

        set("ojos.forma", eyeAspect > 0.42 ? "redondeados" : eyeAspect > 0.28 ? "almendrados" : "rasgados",
            .observed, 0.68, "Altura \(Int(eyeAspect * 100))% del ancho del ojo.")
        let spacing = Double(interEye / max(1, eyeWidth))
        set("ojos.separacion", spacing < 0.92 ? "próximos" : spacing > 1.2 ? "separados" : "proporcionados",
            .observed, 0.72, "Distancia entre ojos ≈ \(String(format: "%.2f", spacing)) × el ancho de un ojo.")
        set("ojos.parpados", eyeAspect > 0.4 ? "párpado visible" : "párpado poco visible", .estimated, 0.35,
            "Estimado por la apertura palpebral.")
        if let color = averageColor(ciImage, topLeftRect: CGRect(
            x: eyeCenters.left.x - eyeWidth * 0.15,
            y: eyeCenters.left.y - eyeHeight * 0.15,
            width: max(2, eyeWidth * 0.3),
            height: max(2, eyeHeight * 0.3)
        ), imageHeight: height) {
            let luminance = 0.299 * color.red + 0.587 * color.green + 0.114 * color.blue
            let label = luminance < 0.22 ? "oscuro" : luminance < 0.42 ? "castaño / avellana" : luminance < 0.62 ? "verde / miel" : "claro"
            set("ojos.color", label, .estimated, 0.4,
                "Media RGB sobre la zona del ojo. El iris real no se confirma con esta resolución.")
        }

        // Cejas
        if let brows = boundingRect(face.imagePoints(face.leftEyebrow)) {
            let lift = (eyeCenters.left.y - brows.midY) / max(1, eyeHeight)
            set("cejas.forma", lift > 1.6 ? "arqueadas" : lift > 1.1 ? "ligeramente arqueadas" : "rectas",
                .estimated, 0.44, "Estimado por la altura del arco respecto al ojo.")
            set("cejas.densidad", lift > 1.5 ? "densas" : "definidas", .estimated, 0.3,
                "Estimado por el contorno detectado, no por el vello real.")
        }

        // Nariz
        if let noseRect {
            let noseRatio = Double(noseRect.width / max(1, faceWidth))
            set("nariz.ancho", noseRatio > 0.3 ? "ancha" : noseRatio > 0.22 ? "media" : "estrecha",
                .observed, 0.62, "Ancho alar \(Int(noseRatio * 100))% del rostro.")
        }

        // Labios
        if let lips = boundingRect(face.imagePoints(face.outerLips)) {
            let lipRatio = Double(lips.height / max(1, faceHeight))
            set("labios.grosor", lipRatio > 0.075 ? "labios llenos" : lipRatio > 0.05 ? "labios medios" : "labios finos",
                .observed, 0.66, "Altura de los labios \(Int(lipRatio * 100))% de la altura del rostro.")
            let corners = face.imagePoints(face.outerLips)
            if let left = corners.min(by: { $0.x < $1.x }), let right = corners.max(by: { $0.x < $1.x }) {
                let smileLift = (lips.midY - (left.y + right.y) / 2) / max(1, lips.height)
                let smiling = smileLift > -0.05
                set("labios.sonrisa", smiling ? "comisuras elevadas" : "comisuras neutras", .estimated, 0.35,
                    "Estimado por la posición de las comisuras; no sustituye a un detector de expresión.")
                set("expresion.base", smiling ? "sonriente" : "relajada", .estimated, 0.4, nil)
            }
        }

        // Piel
        let cheekRect = CGRect(
            x: faceRect.minX + faceWidth * 0.18,
            y: faceRect.minY + faceHeight * 0.55,
            width: max(4, faceWidth * 0.22),
            height: max(4, faceHeight * 0.12)
        )
        if let cheek = averageColor(ciImage, topLeftRect: cheekRect, imageHeight: height) {
            let luminance = 0.299 * cheek.red + 0.587 * cheek.green + 0.114 * cheek.blue
            let warm = Double(cheek.red - cheek.blue)
            let level = luminance > 0.8 ? "muy claro" : luminance > 0.71 ? "claro" : luminance > 0.62 ? "medio claro" : luminance > 0.52 ? "medio" : luminance > 0.41 ? "medio oscuro" : "oscuro"
            set("piel.tono", level, .observed, 0.55,
                "Media de la mejilla sujeta a la luz de la foto: canales R \(Int(cheek.red * 255)), G \(Int(cheek.green * 255)), B \(Int(cheek.blue * 255)).")
            let undertone = warm > 0.16 ? "cálido" : warm > 0.09 ? "neutro-cálido" : "frío"
            set("piel.subtono", undertone, .estimated, 0.38,
                "Estimado por el balance de color de la imagen.")
        }
        set("piel.textura", detail > 0.55 ? "detalle visible" : detail > 0.28 ? "textura media" : "textura poco definida",
            .estimated, 0.42, "Energía de detalle local \(String(format: "%.2f", detail)).")
        set("piel.lineas", detail > 0.6 && quality > 0.5 ? "líneas suaves visibles" : "no concluyente",
            detail > 0.6 && quality > 0.5 ? .estimated : .unknown, 0.3,
            "No se confirman líneas finas sin luz rasante.")

        // Cabello
        let hairRect = CGRect(
            x: faceRect.minX + faceWidth * 0.2,
            y: max(0, faceRect.minY - faceHeight * 0.18),
            width: max(4, faceWidth * 0.6),
            height: max(4, faceHeight * 0.08)
        )
        if let hair = averageColor(ciImage, topLeftRect: hairRect, imageHeight: height) {
            let luminance = 0.299 * hair.red + 0.587 * hair.green + 0.114 * hair.blue
            let warm = Double(hair.red - hair.blue)
            let label: String
            if luminance > 0.72 { label = warm > 0.1 ? "rubio dorado" : "rubio ceniza" }
            else if luminance > 0.51 { label = warm > 0.12 ? "castaño claro cálido" : "castaño claro frío" }
            else if luminance > 0.31 { label = warm > 0.1 ? "castaño" : "castaño oscuro" }
            else if luminance > 0.18 { label = "muy oscuro" }
            else { label = "negro" }
            set("cabello.color", label, .estimated, 0.36,
                "Media \(Int(hair.red * 255)), \(Int(hair.green * 255)), \(Int(hair.blue * 255)) sobre la frente. La luz altera el matiz.")
        }

        return traits
    }

    // MARK: - Color medio

    private static func averageColor(_ image: CIImage, topLeftRect: CGRect, imageHeight: CGFloat) -> CIColor? {
        let ciRect = CGRect(
            x: topLeftRect.minX,
            y: imageHeight - topLeftRect.maxY,
            width: max(1, topLeftRect.width),
            height: max(1, topLeftRect.height)
        ).intersection(image.extent)
        guard ciRect.width > 1, ciRect.height > 1 else { return nil }
        guard let filter = CIFilter(name: "CIAreaAverage") else { return nil }
        filter.setValue(image.cropped(to: ciRect), forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: ciRect), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return nil }

        var bitmap = [UInt8](repeating: 0, count: 4)
        PhotoIO.sharedContext.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return CIColor(
            red: CGFloat(bitmap[0]) / 255,
            green: CGFloat(bitmap[1]) / 255,
            blue: CGFloat(bitmap[2]) / 255
        )
    }

    private static func boundingRect(_ points: [CGPoint]) -> CGRect? {
        guard let first = points.first else { return nil }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for point in points {
            minX = min(minX, point.x); maxX = max(maxX, point.x)
            minY = min(minY, point.y); maxY = max(maxY, point.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
