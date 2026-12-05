//
//  PhotoDetailView.swift
//  PhotoAIStudio
//

import SwiftUI

struct EditorTarget: Identifiable {
    let id = UUID()
    var photo: PhotoAsset
    var moduleID: String
}

struct PhotoDetailView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let photo: PhotoAsset
    @State private var selectedID: UUID
    @State private var showDelete = false
    @State private var compare = false
    @State private var editing: EditorTarget?
    @State private var image: UIImage?
    @State private var originalImage: UIImage?
    @State private var shareURL: URL?

    init(photo: PhotoAsset) {
        self.photo = photo
        _selectedID = State(initialValue: photo.id)
    }

    private var current: PhotoAsset {
        model.photos.first { $0.id == selectedID } ?? photo
    }

    private var lineage: [PhotoAsset] { model.lineage(of: current) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                imageArea
                versionChips
                actions
                quickModules
                metadata
                history
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle(current.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 14) {
                    Button {
                        model.toggleFavorite(current)
                    } label: {
                        Image(systemName: current.favorite ? "star.fill" : "star")
                    }
                    Menu {
                        if let url = shareURL {
                            ShareLink(item: url) { Label("Exportar", systemImage: "square.and.arrow.up") }
                        }
                        Button("Borrar fotografía", role: .destructive) { showDelete = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .task(id: current.id) { await loadImages() }
        .fullScreenCover(item: $editing) { target in
            EditorView(photo: target.photo, initialModule: target.moduleID) { saved in
                selectedID = saved.id
            }
            .environmentObject(model)
        }
        .confirmationDialog("Se borrarán esta imagen y todas las versiones creadas a partir de ella.",
                            isPresented: $showDelete, titleVisibility: .visible) {
            Button("Borrar definitivamente", role: .destructive) {
                model.deletePhotoTree(current)
                dismiss()
            }
            Button("Cancelar", role: .cancel) {}
        }
    }

    private var imageArea: some View {
        ZStack {
            Palette.nude.opacity(0.35)
            if let shown = compare ? originalImage : image {
                Image(uiImage: shown)
                    .resizable()
                    .scaledToFit()
            } else {
                ProgressView().tint(Palette.champagne)
            }
        }
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(alignment: .topLeading) {
            if lineage.count > 1 {
                Button(compare ? "Después" : "Antes") { compare.toggle() }
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Palette.ink.opacity(0.55))
                    .foregroundStyle(Palette.ivory)
                    .clipShape(Capsule())
                    .padding(10)
            }
        }
    }

    private var versionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(lineage.enumerated()), id: \.element.id) { index, item in
                    Button(index == 0 ? "Original" : "Copia \(index)") {
                        selectedID = item.id
                        compare = false
                    }
                    .font(.system(size: 11.5))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(selectedID == item.id ? Palette.ink : Palette.warm)
                    .foregroundStyle(selectedID == item.id ? Palette.ivory : Palette.inkSoft)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(selectedID == item.id ? Color.clear : Palette.line))
                }
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 8) {
            Button {
                editing = EditorTarget(photo: current, moduleID: "edicion")
            } label: {
                Label("Editar", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(PrimaryButtonStyle())

            if let url = shareURL {
                ShareLink(item: url) {
                    Label("Exportar", systemImage: "square.and.arrow.up")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Palette.warm)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Palette.line))
                }
            }
        }
        .padding(.top, 4)
    }

    private var quickModules: some View {
        VStack(alignment: .leading, spacing: 8) {
            SmallCaps(text: "Módulos rápidos")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["edicion", "piel", "rescate", "rostro", "encuadre"], id: \.self) { id in
                        if let module = ModuleCatalog.module(id) {
                            Button {
                                editing = EditorTarget(photo: current, moduleID: id)
                            } label: {
                                Label(module.name, systemImage: module.symbol)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Palette.ink)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Palette.warm)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(Palette.line))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps(text: "Ficha del resultado")
            row("Versión", current.isOriginal ? "Original (nunca modificado)" : "Copia \(lineage.count - 1)")
            row("Módulo", current.module)
            row("Motor", current.engine)
            row("Perfil Maestro", current.profileVersion.map { "v\($0)" } ?? "no aplicado")
            row("Procesado", current.durationMS > 0 ? String(format: "%.1f s", Double(current.durationMS) / 1000) : "—")
            row("Tamaño", "\(current.width) × \(current.height)")
            row("Fecha", current.createdAt.formatted(date: .abbreviated, time: .shortened))
            if !current.notices.isEmpty {
                Divider().overlay(Palette.line)
                ForEach(current.notices, id: \.self) { notice in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle").font(.system(size: 11)).foregroundStyle(Palette.champagne)
                        Text(notice).font(.system(size: 11)).foregroundStyle(Palette.inkSoft)
                    }
                }
            }
        }
        .padding(16)
        .card()
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps(text: "Historial de esta fotografía")
            ForEach(Array(lineage.reversed().enumerated()), id: \.element.id) { index, item in
                Button {
                    selectedID = item.id
                    compare = false
                } label: {
                    HStack(spacing: 12) {
                        PhotoThumbnail(photo: item)
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(index == 0 ? "Original" : item.module)
                                .font(.system(size: 12.5))
                                .foregroundStyle(Palette.ink)
                            Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.inkSoft)
                        }
                        Spacer()
                        if item.id == selectedID {
                            Text("VISTA")
                                .font(.system(size: 9, weight: .semibold))
                                .tracking(1)
                                .foregroundStyle(Palette.gold)
                        }
                    }
                    .padding(10)
                    .card()
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).font(.system(size: 12)).foregroundStyle(Palette.inkSoft)
            Spacer()
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 190, alignment: .trailing)
        }
    }

    private func loadImages() async {
        let reference = model.photos.first { $0.id == selectedID } ?? photo
        image = model.image(for: reference)
        let chain = model.lineage(of: reference)
        originalImage = chain.first.flatMap { model.image(for: $0) }
        shareURL = try? model.exportFile(for: reference)
    }
}
