//
//  AssistantView.swift
//  PhotoAIStudio
//
//  Instrucciones en lenguaje natural interpretadas en el iPhone.
//  Nunca envía la fotografía ni las referencias a un servicio externo.
//

import SwiftUI

struct AssistantView: View {
    @EnvironmentObject private var model: AppModel

    @State private var selectedID: UUID?
    @State private var instruction = ""
    @State private var plan: AssistantPlan?
    @State private var running = false
    @State private var result: PhotoAsset?
    @State private var error: String?
    @State private var faceAvailable = false

    private let examples = [
        "Recupera los detalles de mis ojos con mi Perfil Maestro, aclara ligeramente la luz y no cambies nada más",
        "Suaviza la piel sin efecto plástico y quita las ojeras",
        "Recupera la nitidez de una foto antigua con ruido",
        "Dale un acabado editorial: más contraste, un poco de viñeta y blanco y negro"
    ]

    private var selected: PhotoAsset? {
        if let selectedID, let found = model.libraryPhotos.first(where: { $0.id == selectedID }) { return found }
        return model.libraryPhotos.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    photoPicker
                    editor
                    if let plan { planView(plan) }
                    if let error {
                        Text(error).font(.system(size: 12)).foregroundStyle(Palette.danger)
                    }
                    if let result {
                        resultCard(result)
                    }
                    disclaimer
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .screenBackground()
            .navigationTitle("Asistente IA")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: PhotoAsset.self) { photo in
                PhotoDetailView(photo: photo)
            }
            .task(id: selected?.id) { await inspectFace() }
        }
    }

    private var photoPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            SmallCaps(text: "Fotografía")
            if model.libraryPhotos.isEmpty {
                Text("La biblioteca está vacía. Importa una fotografía para usar el asistente.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(model.libraryPhotos.prefix(20))) { photo in
                            Button {
                                selectedID = photo.id
                                plan = nil
                                result = nil
                            } label: {
                                PhotoThumbnail(photo: photo)
                                    .frame(width: 62, height: 78)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(photo.id == selected?.id ? Palette.champagne : Color.clear, lineWidth: 2)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextEditor(text: $instruction)
                .font(.system(size: 14))
                .frame(height: 110)
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(Palette.warm)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.line))
                .overlay(alignment: .topLeading) {
                    if instruction.isEmpty {
                        Text("Ej. Recupera los detalles de mis ojos utilizando mi Perfil Maestro, aclara ligeramente el cabello y no cambies nada más.")
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.inkSoft.opacity(0.7))
                            .padding(.horizontal, 15)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(examples, id: \.self) { example in
                        Button(String(example.prefix(44)) + "…") {
                            instruction = example
                        }
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.inkSoft)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Palette.warm)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Palette.line))
                    }
                }
            }

            HStack {
                HStack(spacing: 6) {
                    Image(systemName: faceAvailable ? "face.smiling" : "person.crop.circle.badge.questionmark")
                        .font(.system(size: 11))
                    Text(faceAvailable ? "rostro detectado" : "sin máscara facial").font(.system(size: 10.5))
                    if let version = model.profile?.version, model.profile?.referenceIDs.isEmpty == false {
                        Text("perfil v\(version)").font(.system(size: 10.5)).foregroundStyle(Palette.gold)
                    }
                }
                .foregroundStyle(Palette.inkSoft)
                Spacer()
                Button("Interpretar") {
                    plan = InstructionParser.interpret(instruction, hasProfile: !(model.profile?.referenceIDs.isEmpty ?? true))
                    result = nil
                    error = nil
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.ivory)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Palette.ink)
                .clipShape(Capsule())
                .disabled(instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func planView(_ plan: AssistantPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(plan.summary).font(.system(size: 13))
            ForEach(plan.steps) { step in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(red: 0.24, green: 0.42, blue: 0.21))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title).font(.system(size: 12.5))
                        Text(step.detail).font(.system(size: 11)).foregroundStyle(Palette.inkSoft)
                    }
                }
            }
            ForEach(plan.warnings, id: \.self) { warning in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle").font(.system(size: 11)).foregroundStyle(Palette.champagne)
                    Text(warning).font(.system(size: 11)).foregroundStyle(Palette.inkSoft)
                }
            }
            if let provider = plan.needsProvider {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Necesita proveedor externo", systemImage: "lock")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(provider).font(.system(size: 11.5))
                }
                .foregroundStyle(Color(red: 0.54, green: 0.42, blue: 0.12))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.98, green: 0.95, blue: 0.87))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if plan.hasOperations && selected != nil {
                Button {
                    Task { await apply(plan) }
                } label: {
                    if running {
                        ProgressView().tint(Palette.ivory)
                    } else {
                        Text("Aplicar y guardar versión")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(running)
            }
        }
        .padding(16)
        .card()
    }

    private func resultCard(_ photo: PhotoAsset) -> some View {
        VStack(spacing: 8) {
            Text("VERSIÓN GUARDADA")
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(Color(red: 0.24, green: 0.42, blue: 0.21))
            Text("El resultado se ha guardado como copia nueva. El original sigue intacto.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
            NavigationLink(value: photo) {
                Text("Ver resultado")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.gold)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .card()
    }

    private var disclaimer: some View {
        VStack(alignment: .leading, spacing: 6) {
            SmallCaps(text: "Qué hace y qué no")
            Text("El asistente interpreta tu frase en el iPhone y la traduce a operaciones reales del motor de Core Image. No envía la fotografía a ningún servicio, no inventa resultados y te avisa antes de cualquier operación que necesite un proveedor externo o tenga coste.")
                .font(.system(size: 11.5))
                .foregroundStyle(Palette.inkSoft)
        }
        .padding(16)
        .card()
    }

    private func inspectFace() async {
        guard let selected, let image = model.image(for: selected) else {
            faceAvailable = false
            return
        }
        guard let cgImage = PhotoIO.cgImage(PhotoIO.downscale(image, maxSide: 1200)) else { return }
        let geometry = await Task.detached(priority: .userInitiated) {
            FaceAnalyzer.detect(in: cgImage)
        }.value
        faceAvailable = geometry != nil
    }

    private func apply(_ plan: AssistantPlan) async {
        guard let photo = selected, let image = model.image(for: photo) else {
            error = "No se pudo leer la fotografía."
            return
        }
        running = true
        error = nil
        defer { running = false }

        let started = Date()
        let working = PhotoIO.downscale(image, maxSide: 2000)
        let ops = plan.ops
        let outcome = await Task.detached(priority: .userInitiated) { () -> (UIImage?, Bool) in
            var geometry: FaceGeometry?
            if let cgImage = PhotoIO.cgImage(PhotoIO.downscale(working, maxSide: 1400)) {
                geometry = FaceAnalyzer.detect(in: cgImage)
            }
            let rendered = EditPipeline.render(working, ops: ops, face: geometry, maxSide: 2400)
            return (rendered, geometry != nil)
        }.value

        guard let rendered = outcome.0 else {
            error = "El motor no pudo componer la imagen."
            return
        }

        var notices = plan.warnings
        if ops.needsFace && !outcome.1 {
            notices.append("No se ha detectado un rostro en esta foto: los ajustes de piel y ojos no se han aplicado.")
        }
        if plan.usesProfile, let version = model.profile?.version {
            notices.append("Perfil Maestro v\(version) consultado como guía de zonas.")
        }
        if plan.needsProvider != nil {
            notices.append("Operación generativa omitida: requiere proveedor externo.")
        }
        notices.append("Original intacto: guardado como versión nueva.")

        do {
            let created = try model.saveVersion(
                parent: photo,
                image: rendered,
                ops: ops,
                module: "Asistente IA",
                notices: notices,
                faceCount: outcome.1 ? 1 : 0,
                durationMS: Int(Date().timeIntervalSince(started) * 1000)
            )
            result = created
        } catch {
            self.error = error.localizedDescription
        }
    }
}
