//
//  EditorView.swift
//  PhotoAIStudio
//
//  Editor de módulos sobre el motor de Core Image. El original nunca se toca:
//  cada guardado crea una copia con su propia ficha y su versión de perfil.
//

import SwiftUI

struct EditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let photo: PhotoAsset
    let initialModule: String
    var onSaved: (PhotoAsset) -> Void

    @State private var source: UIImage?
    @State private var face: FaceGeometry?
    @State private var ops = EditOps()
    @State private var module = "edicion"
    @State private var preview: UIImage?
    @State private var showOriginal = false
    @State private var cropMode = false
    @State private var cropDraft: CropRect?
    @State private var dragStart: CGPoint?
    @State private var variants: [Variant] = []
    @State private var variantRound = 0
    @State private var generating = false
    @State private var saving = false
    @State private var error: String?
    @State private var started = Date()

    struct Variant: Identifiable {
        let id: String
        let image: UIImage
        let ops: EditOps
    }

    private static let editorModules = ["edicion", "piel", "rescate", "rostro", "encuadre", "cabello", "cuerpo", "vestuario"]

    private var moduleInfo: FeatureModule? { ModuleCatalog.module(module) }
    private var moduleName: String { moduleInfo?.name ?? "Editor" }
    private var blocked: Bool { moduleInfo?.status == .provider || moduleInfo?.status == .pending }
    private var needsFace: Bool { module == "piel" || module == "rostro" }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                imageArea
                Divider().overlay(Palette.line)
                controls
                if let error {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.danger)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }
            }
            .screenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(moduleName).font(.system(size: 13, weight: .medium))
                        Text("perfil v\(model.profile?.version ?? 1)")
                            .font(.system(size: 9))
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Guardando…" : "Guardar") {
                        Task { await save() }
                    }
                    .disabled(saving || source == nil || blocked)
                }
            }
            .task { await prepare() }
            .task(id: renderKey) { await renderPreview() }
            .onAppear {
                module = initialModule
                cropMode = initialModule == "encuadre"
                started = Date()
            }
        }
    }

    // MARK: - Imagen

    private var imageArea: some View {
        GeometryReader { geo in
            ZStack {
                Palette.nude.opacity(0.3)
                if let shown = showOriginal ? source : preview {
                    Image(uiImage: shown)
                        .resizable()
                        .scaledToFit()
                } else {
                    ProgressView().tint(Palette.champagne)
                }
                if cropMode, let shown = preview ?? source {
                    cropOverlay(image: shown, in: geo.size)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(height: 350)
        .overlay(alignment: .bottomTrailing) {
            Button {
                showOriginal.toggle()
            } label: {
                Image(systemName: showOriginal ? "eye.slash" : "eye")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 40, height: 40)
                    .background(Palette.warm.opacity(0.92))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Palette.line))
            }
            .padding(12)
        }
    }

    private func fittedRect(for image: UIImage, in bounds: CGSize) -> CGRect {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return CGRect(origin: .zero, size: bounds) }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(
            x: (bounds.width - fitted.width) / 2,
            y: (bounds.height - fitted.height) / 2,
            width: fitted.width,
            height: fitted.height
        )
    }

    private func cropOverlay(image: UIImage, in bounds: CGSize) -> some View {
        let rect = fittedRect(for: image, in: bounds)
        let active = cropDraft ?? ops.crop
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Palette.ink.opacity(0.28))
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
            if let active {
                Rectangle()
                    .stroke(Color.white, lineWidth: 1)
                    .frame(width: active.width * rect.width, height: active.height * rect.height)
                    .position(
                        x: rect.minX + (active.x + active.width / 2) * rect.width,
                        y: rect.minY + (active.y + active.height / 2) * rect.height
                    )
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard rect.width > 0, rect.height > 0 else { return }
                    let start = dragStart ?? CGPoint(
                        x: min(max((value.startLocation.x - rect.minX) / rect.width, 0), 1),
                        y: min(max((value.startLocation.y - rect.minY) / rect.height, 0), 1)
                    )
                    if dragStart == nil { dragStart = start }
                    let current = CGPoint(
                        x: min(max((value.location.x - rect.minX) / rect.width, 0), 1),
                        y: min(max((value.location.y - rect.minY) / rect.height, 0), 1)
                    )
                    cropDraft = CropRect(
                        x: Double(min(start.x, current.x)),
                        y: Double(min(start.y, current.y)),
                        width: Double(abs(current.x - start.x)),
                        height: Double(abs(current.y - start.y))
                    )
                }
                .onEnded { _ in
                    dragStart = nil
                }
        )
    }

    // MARK: - Controles

    private var controls: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                moduleChips

                if blocked {
                    blockedPanel
                } else if module == "encuadre" {
                    encuadreControls
                } else {
                    presets
                    if needsFace && face == nil {
                        notice("No se ha detectado un rostro en esta foto: los ajustes de piel y ojos quedan desactivados.", tone: .warning)
                    }
                    sliders
                    if module == "rescate" { rescateControls }
                }

                HStack {
                    Button {
                        ops = EditOps()
                        cropDraft = nil
                    } label: {
                        Label("Restablecer", systemImage: "arrow.counterclockwise")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
                    Spacer()
                    Text(face == nil ? "sin máscara facial" : "rostro detectado")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(face == nil ? Palette.inkSoft : Color(red: 0.24, green: 0.42, blue: 0.21))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Palette.warm)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Palette.line))
                }
                .padding(.top, 4)
            }
            .padding(16)
        }
        .frame(maxHeight: .infinity)
    }

    private var moduleChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(Self.editorModules, id: \.self) { id in
                    if let item = ModuleCatalog.module(id) {
                        Button {
                            module = id
                            cropMode = id == "encuadre"
                            variants = []
                        } label: {
                            Label(item.name.components(separatedBy: " ").first ?? item.name, systemImage: item.symbol)
                                .font(.system(size: 11.5))
                                .foregroundStyle(module == id ? Palette.ivory : Palette.inkSoft)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(module == id ? Palette.ink : Palette.warm)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(module == id ? Color.clear : Palette.line))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var presets: some View {
        HStack(spacing: 7) {
            ForEach(Array(Self.presets(for: module).enumerated()), id: \.offset) { _, preset in
                Button(preset.name) {
                    ops = preset.ops
                }
                .font(.system(size: 11.5))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Palette.warm)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Palette.line))
            }
        }
    }

    private var sliders: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Self.sliders(for: module)) { spec in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(spec.title).font(.system(size: 13))
                        Spacer()
                        Text(String(format: "%+.0f", ops[keyPath: spec.keyPath]))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Palette.inkSoft)
                    }
                    Slider(
                        value: Binding(
                            get: { ops[keyPath: spec.keyPath] },
                            set: { ops[keyPath: spec.keyPath] = $0 }
                        ),
                        in: spec.range
                    )
                    .tint(Palette.champagne)
                    .disabled(spec.needsFace && face == nil)
                    if let hint = spec.hint {
                        Text(hint).font(.system(size: 10.5)).foregroundStyle(Palette.inkSoft)
                    }
                }
            }
        }
    }

    private var encuadreControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Arrastra sobre la imagen para recortar. El original nunca se modifica.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSoft)
            HStack(spacing: 8) {
                Button("Centro 80%") {
                    cropDraft = CropRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
                    cropMode = true
                }
                Button("4:5") {
                    cropDraft = CropRect(x: 0.1, y: 0.05, width: 0.8, height: 0.85)
                    cropMode = true
                }
                Button("Aplicar") {
                    if let cropDraft { ops.crop = cropDraft }
                    cropMode = false
                }
                .disabled(cropDraft == nil)
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Palette.ink)
            HStack(spacing: 8) {
                Button("Girar 90°") {
                    guard let source else { return }
                    let rotated = PhotoIO.rotated(source, degrees: 90)
                    self.source = rotated
                    self.preview = rotated
                    ops.crop = nil
                    cropDraft = nil
                    Task { await detectFace(in: rotated) }
                }
                Button("Quitar recorte") {
                    ops.crop = nil
                    cropDraft = nil
                    cropMode = true
                }
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Palette.ink)

            HStack {
                Text("Ampliar ×2").font(.system(size: 13))
                Spacer()
                Toggle("", isOn: Binding(
                    get: { ops.upscale > 1.01 },
                    set: { ops.upscale = $0 ? 2 : 1 }
                ))
                .labelsHidden()
                .tint(Palette.champagne)
            }
            notice("La extensión generativa, el clonado y la eliminación de objetos necesitan un modelo de inpainting: pendiente.", tone: .neutral)
        }
    }

    private var rescateControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button("Tanda 1 · 12 alternativas") { Task { await generateVariants(round: 0) } }
                Button("Tanda 2 · 12 alternativas") { Task { await generateVariants(round: 1) } }
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Palette.ink)
            .disabled(generating)

            if generating || !variants.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Tanda \(variantRound + 1) · \(variants.count) de 12")
                            .font(.system(size: 11.5))
                        if generating { ProgressView().scaleEffect(0.7) }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(variants) { variant in
                            Button {
                                ops = variant.ops
                                variants = []
                            } label: {
                                Image(uiImage: variant.image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(height: 76)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Alternativas locales de restauración. Ninguna reconstruye el rostro: eso requiere proveedor externo.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.inkSoft)
                }
                .padding(12)
                .card()
            }
        }
    }

    private var blockedPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Este módulo necesita un proveedor externo", systemImage: "info.circle")
                .font(.system(size: 13, weight: .medium))
            Text(moduleInfo?.needsProvider ?? "Pendiente de integrar un modelo.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSoft)
            Text("La app no muestra resultados falsos: no hay simulación de esta función.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.inkSoft)
            Button("Volver a la edición local") { module = "edicion" }
                .font(.system(size: 12))
                .foregroundStyle(Palette.gold)
                .padding(.top, 4)
        }
        .padding(16)
        .card()
    }

    private func notice(_ text: String, tone: NoticeTone) -> some View {
        let color: Color = tone == .warning ? Color(red: 0.54, green: 0.42, blue: 0.12) : Palette.inkSoft
        let background: Color = tone == .warning ? Color(red: 0.98, green: 0.95, blue: 0.87) : Palette.warm
        return Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(color)
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    enum NoticeTone { case warning, neutral }

    // MARK: - Trabajo

    private var renderKey: String {
        let values = [
            ops.exposure, ops.contrast, ops.highlights, ops.shadows, ops.temperature, ops.tint,
            ops.saturation, ops.sharpness, ops.clarity, ops.denoise, ops.skinSmooth,
            ops.skinTexture, ops.underEye, ops.eyeBright, ops.vignette, ops.grain, ops.upscale
        ].map { String(Int($0)) }
        let crop = ops.crop.map { "\(Int($0.x * 100))-\(Int($0.y * 100))-\(Int($0.width * 100))-\(Int($0.height * 100))" } ?? "none"
        return values.joined(separator: "-") + crop
    }

    private func prepare() async {
        guard source == nil else { return }
        guard let full = model.image(for: photo) else {
            error = "No se pudo leer la fotografía."
            return
        }
        let working = PhotoIO.downscale(full, maxSide: 2000)
        source = working
        if photo.ops != nil { ops = photo.ops! }
        await detectFace(in: working)
    }

    private func detectFace(in image: UIImage) async {
        guard let cgImage = PhotoIO.cgImage(PhotoIO.downscale(image, maxSide: 1400)) else { return }
        face = await Task.detached(priority: .userInitiated) {
            FaceAnalyzer.detect(in: cgImage)
        }.value
    }

    private func renderPreview() async {
        guard let source else { return }
        let currentOps = ops
        let currentFace = face
        try? await Task.sleep(nanoseconds: 120_000_000)
        let rendered = await Task.detached(priority: .userInitiated) {
            EditPipeline.render(source, ops: currentOps, face: currentFace, maxSide: 900)
        }.value
        if !Task.isCancelled {
            preview = rendered
        }
    }

    private func generateVariants(round: Int) async {
        guard let source else { return }
        variantRound = round
        generating = true
        variants = []
        let base = ops
        let currentFace = face
        for (index, combo) in Self.combos(round: round).enumerated() {
            var variantOps = base
            variantOps.denoise = combo.0
            variantOps.sharpness = combo.1
            variantOps.clarity = combo.2
            variantOps.exposure = combo.3
            variantOps.temperature = 4
            variantOps.upscale = 1
            if let rendered = await Task.detached(priority: .userInitiated, operation: {
                EditPipeline.render(source, ops: variantOps, face: currentFace, maxSide: 520)
            }).value {
                variants.append(Variant(id: "\(round)-\(index)", image: rendered, ops: variantOps))
            }
        }
        generating = false
    }

    private func save() async {
        guard let source else { return }
        saving = true
        error = nil
        defer { saving = false }

        let currentOps = ops
        let currentFace = face
        let rendered = await Task.detached(priority: .userInitiated) {
            EditPipeline.render(source, ops: currentOps, face: currentFace, maxSide: 2400)
        }.value

        guard let rendered else {
            error = "El motor no pudo componer la imagen."
            return
        }

        var notices = ["Original intacto: este resultado se guarda como una copia independiente."]
        if currentOps.needsFace {
            notices.append(currentFace == nil
                ? "No se detectó un rostro: las operaciones de piel y ojos no se han aplicado."
                : "Operaciones de piel y ojos limitadas a la máscara facial detectada por Vision.")
        }
        if currentOps.upscale > 1.01 {
            notices.append("Ampliación ×2 por remuestreo Lanczos: no inventa detalle inexistente.")
        }
        if module == "rescate" {
            notices.append("Rescate local: sin reconstrucción facial generativa (requiere proveedor externo).")
        }
        if currentFace != nil, model.profile?.referenceIDs.isEmpty == false {
            notices.append("Perfil Maestro v\(model.profile?.version ?? 1) consultado como referencia de identidad.")
        }

        do {
            let created = try model.saveVersion(
                parent: photo,
                image: rendered,
                ops: currentOps,
                module: moduleName,
                notices: notices,
                faceCount: currentFace == nil ? 0 : 1,
                durationMS: Int(Date().timeIntervalSince(started) * 1000)
            )
            onSaved(created)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: - Especificaciones

    struct SliderSpec: Identifiable {
        var id: String { title }
        var title: String
        var keyPath: WritableKeyPath<EditOps, Double>
        var range: ClosedRange<Double> = 0...100
        var hint: String?
        var needsFace = false
    }

    struct Preset {
        var name: String
        var ops: EditOps
    }

    static func sliders(for module: String) -> [SliderSpec] {
        switch module {
        case "edicion":
            return [
                SliderSpec(title: "Exposición", keyPath: \.exposure, range: -100...100),
                SliderSpec(title: "Contraste", keyPath: \.contrast, range: -100...100),
                SliderSpec(title: "Altas luces", keyPath: \.highlights, range: -100...100),
                SliderSpec(title: "Sombras", keyPath: \.shadows, range: -100...100),
                SliderSpec(title: "Nitidez", keyPath: \.sharpness),
                SliderSpec(title: "Claridad", keyPath: \.clarity),
                SliderSpec(title: "Reducción de ruido", keyPath: \.denoise),
                SliderSpec(title: "Temperatura", keyPath: \.temperature, range: -100...100),
                SliderSpec(title: "Matiz", keyPath: \.tint, range: -100...100),
                SliderSpec(title: "Saturación", keyPath: \.saturation, range: -100...100),
                SliderSpec(title: "Viñeteado", keyPath: \.vignette),
                SliderSpec(title: "Grano", keyPath: \.grain)
            ]
        case "piel":
            return [
                SliderSpec(title: "Suavizado de piel", keyPath: \.skinSmooth, hint: "Solo dentro de la piel detectada: ojos, cejas y labios quedan fuera.", needsFace: true),
                SliderSpec(title: "Conservar textura", keyPath: \.skinTexture, hint: "Más textura = retoque más natural.", needsFace: true),
                SliderSpec(title: "Ojeras", keyPath: \.underEye, needsFace: true),
                SliderSpec(title: "Brillo de ojos", keyPath: \.eyeBright, needsFace: true),
                SliderSpec(title: "Luz general", keyPath: \.exposure, range: -100...100),
                SliderSpec(title: "Contraste", keyPath: \.contrast, range: -100...100)
            ]
        case "rostro":
            return [
                SliderSpec(title: "Brillo de la mirada", keyPath: \.eyeBright, needsFace: true),
                SliderSpec(title: "Ojeras", keyPath: \.underEye, needsFace: true),
                SliderSpec(title: "Definición facial", keyPath: \.sharpness),
                SliderSpec(title: "Luz del rostro", keyPath: \.exposure, range: -100...100)
            ]
        case "rescate":
            return [
                SliderSpec(title: "Reducción de ruido", keyPath: \.denoise),
                SliderSpec(title: "Recuperación de nitidez", keyPath: \.sharpness),
                SliderSpec(title: "Microdetalle", keyPath: \.clarity),
                SliderSpec(title: "Exposición", keyPath: \.exposure, range: -100...100)
            ]
        default:
            return []
        }
    }

    static func presets(for module: String) -> [Preset] {
        switch module {
        case "edicion":
            var editorial = EditOps(); editorial.contrast = 22; editorial.clarity = 20; editorial.shadows = 12; editorial.vignette = 18
            var warm = EditOps(); warm.temperature = 18; warm.saturation = 10; warm.exposure = 5; warm.highlights = 10
            var mono = EditOps(); mono.saturation = -100; mono.contrast = 20; mono.grain = 14
            return [Preset(name: "Limpio", ops: EditOps()), Preset(name: "Editorial", ops: editorial), Preset(name: "Cálido", ops: warm), Preset(name: "B/N", ops: mono)]
        case "piel":
            var natural = EditOps(); natural.skinSmooth = 34; natural.skinTexture = 70; natural.underEye = 26; natural.eyeBright = 16
            var retrato = EditOps(); retrato.skinSmooth = 52; retrato.skinTexture = 60; retrato.underEye = 42; retrato.eyeBright = 26
            return [Preset(name: "Natural", ops: natural), Preset(name: "Retrato", ops: retrato)]
        case "rescate":
            var suave = EditOps(); suave.denoise = 26; suave.sharpness = 24; suave.clarity = 14
            var medio = EditOps(); medio.denoise = 40; medio.sharpness = 40; medio.clarity = 24; medio.exposure = 4
            return [Preset(name: "Suave", ops: suave), Preset(name: "Medio", ops: medio)]
        case "rostro":
            var mirada = EditOps(); mirada.eyeBright = 34; mirada.underEye = 26; mirada.sharpness = 16
            return [Preset(name: "Mirada", ops: mirada)]
        default:
            return []
        }
    }

    static func combos(round: Int) -> [(Double, Double, Double, Double)] {
        let denoise: [Double] = round == 0 ? [18, 32, 46] : [46, 62, 78]
        let sharpness: [Double] = round == 0 ? [22, 40] : [46, 66]
        let exposure: [Double] = round == 0 ? [-4, 2, 8] : [0, 6]
        let clarity: Double = round == 0 ? 16 : 30
        var list: [(Double, Double, Double, Double)] = []
        for d in denoise {
            for s in sharpness {
                for e in exposure {
                    list.append((d, s, clarity, e))
                }
            }
        }
        return Array(list.prefix(12))
    }
}
