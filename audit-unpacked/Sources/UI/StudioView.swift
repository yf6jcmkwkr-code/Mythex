//
//  StudioView.swift
//  PhotoAIStudio
//
//  Catálogo de módulos con su estado real. Ningún módulo pendiente simula resultados.
//

import SwiftUI

struct StudioView: View {
    @EnvironmentObject private var model: AppModel
    @State private var active: FeatureModule?
    @State private var editing: EditorTarget?
    @State private var showStatus = false
    @State private var filter: Int = 0

    private var modules: [FeatureModule] {
        switch filter {
        case 1: return ModuleCatalog.all.filter { $0.status == .ready || $0.status == .partial }
        case 2: return ModuleCatalog.all.filter { $0.status == .provider || $0.status == .pending }
        default: return ModuleCatalog.all
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    profileCard
                    picker
                    ForEach(modules) { module in
                        Button {
                            active = module
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: module.symbol)
                                    .font(.system(size: 16, weight: .light))
                                    .foregroundStyle(Palette.champagne)
                                    .frame(width: 40, height: 40)
                                    .background(Palette.ivory)
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(Palette.line))
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 8) {
                                        Text(module.name).font(.system(size: 14))
                                        StatusBadge(status: module.status)
                                    }
                                    Text(module.tagline)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Palette.inkSoft)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.inkSoft)
                                    .padding(.top, 4)
                            }
                            .padding(14)
                            .card()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .screenBackground()
            .navigationTitle("Estudio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showStatus = true
                    } label: {
                        Image(systemName: "info.circle")
                    }
                }
            }
            .sheet(item: $active) { module in
                ModuleSheet(module: module) { photo in
                    active = nil
                    editing = EditorTarget(photo: photo, moduleID: module.id)
                }
                .presentationDetents([.large])
            }
            .sheet(isPresented: $showStatus) {
                NavigationStack {
                    StatusView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cerrar") { showStatus = false }
                            }
                        }
                }
            }
            .fullScreenCover(item: $editing) { target in
                EditorView(photo: target.photo, initialModule: target.moduleID) { _ in }
                    .environmentObject(model)
            }
        }
    }

    private var profileCard: some View {
        NavigationLink {
            MasterProfileView()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Perfil Maestro").font(.display(19)).foregroundStyle(Palette.ink)
                    Text(model.profile?.referenceIDs.isEmpty == false
                         ? "v\(model.profile?.version ?? 1) · \(model.profile?.referenceIDs.count ?? 0) referencias"
                         : "sin referencias todavía")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Palette.inkSoft)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.inkSoft)
            }
            .padding(16)
            .card()
        }
        .buttonStyle(.plain)
    }

    private var picker: some View {
        HStack(spacing: 6) {
            ForEach([(0, "Todos"), (1, "Funcionan"), (2, "Pendientes")], id: \.0) { item in
                Button(item.1) { filter = item.0 }
                    .font(.system(size: 12))
                    .foregroundStyle(filter == item.0 ? Palette.ivory : Palette.inkSoft)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(filter == item.0 ? Palette.ink : Palette.warm)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(filter == item.0 ? Color.clear : Palette.line))
            }
        }
    }
}

private struct ModuleSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let module: FeatureModule
    var onPick: (PhotoAsset) -> Void

    private var usable: Bool { module.status == .ready || module.status == .partial }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(module.name).font(.display(24))
                    Spacer()
                    StatusBadge(status: module.status)
                }
                Text(module.tagline).font(.system(size: 13)).foregroundStyle(Palette.ink)

                if !module.works.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SmallCaps(text: "Lo que ya hace de verdad")
                        ForEach(module.works, id: \.self) { item in
                            HStack(alignment: .top, spacing: 7) {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color(red: 0.24, green: 0.42, blue: 0.21))
                                Text(item).font(.system(size: 12.5))
                            }
                        }
                    }
                    .padding(16)
                    .card()
                }

                if let missing = module.missing {
                    Text(missing)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(red: 0.54, green: 0.42, blue: 0.12))
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(red: 0.98, green: 0.95, blue: 0.87))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                if let provider = module.needsProvider {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Requiere proveedor externo", systemImage: "lock")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Palette.inkSoft)
                        Text(provider).font(.system(size: 12)).foregroundStyle(Palette.inkSoft)
                        Text("No se ejecuta nada hasta que autorices un proveedor desde Ajustes. Sin autorización, la app no muestra ningún resultado inventado.")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.inkSoft)
                    }
                    .padding(16)
                    .card()
                }

                if usable {
                    SmallCaps(text: "Elige una fotografía")
                    if model.libraryPhotos.isEmpty {
                        Text("Todavía no hay fotografías en la biblioteca. Importa una para empezar.")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.inkSoft)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card()
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(Array(model.libraryPhotos.prefix(18))) { photo in
                                Button { onPick(photo) } label: {
                                    PhotoThumbnail(photo: photo)
                                        .aspectRatio(3.0 / 4.0, contentMode: .fill)
                                        .frame(maxWidth: .infinity)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } else {
                    Text("Mientras este módulo no esté conectado puedes seguir editando con los módulos locales o describir la idea al asistente.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            .padding(18)
        }
        .screenBackground()
    }
}

// MARK: - Estado real

struct StatusView: View {
    @EnvironmentObject private var model: AppModel

    private let tests: [(String, String, String)] = [
        ("Perfil Maestro: creación y persistencia", "Sí", "Se guarda por cuenta en el contenedor de la app y se reanaliza desde sus referencias."),
        ("Varias referencias en un mismo perfil", "Sí", "Se combinan por mayoría y se guarda el número de fuentes."),
        ("Análisis facial local", "Sí", "Vision + landmarks: los rasgos no medibles quedan marcados."),
        ("Mismo perfil desde todos los módulos", "Sí", "Cada resultado guarda la versión del perfil usada."),
        ("Conservación de originales", "Sí", "El original es un archivo aparte que nunca se reescribe."),
        ("Versiones e historial", "Sí", "Cada guardado crea una copia con su padre y su linaje."),
        ("Privacidad y almacenamiento local", "Sí", "Application Support con protección completa de datos; sin subidas."),
        ("Funcionamiento sin conexión", "Sí", "Vision y Core Image son locales; no hay descargas."),
        ("Reconstrucción de identidad generativa", "No", "Requiere proveedor externo con GPU; no se simula."),
        ("Análisis corporal", "No", "Necesita fotografía de cuerpo completo y un modelo de pose no integrado.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Esta lista es el compromiso del documento: ninguna función se marca como terminada por tener interfaz.")
                    .font(.system(size: 12.5))
                    .padding(16)
                    .card()

                SmallCaps(text: "Módulos")
                ForEach(ModuleCatalog.all) { module in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(module.name).font(.system(size: 13.5))
                            StatusBadge(status: module.status)
                        }
                        ForEach(module.works, id: \.self) { item in
                            Text("· \(item)").font(.system(size: 11)).foregroundStyle(Palette.inkSoft)
                        }
                        if let provider = module.needsProvider {
                            Text(provider).font(.system(size: 11)).foregroundStyle(Palette.inkSoft)
                        }
                    }
                    .padding(14)
                    .card()
                }

                SmallCaps(text: "Modelos y licencias")
                ForEach(ModelRegistry.entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(entry.name).font(.system(size: 12.5))
                            Spacer()
                            Text(entry.runsOnDevice ? "EN EL DISPOSITIVO" : "NO INTEGRADO")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(entry.runsOnDevice ? Color(red: 0.24, green: 0.42, blue: 0.21) : Color(red: 0.54, green: 0.42, blue: 0.12))
                        }
                        Text(entry.purpose).font(.system(size: 11)).foregroundStyle(Palette.inkSoft)
                        Text("\(entry.license) · \(entry.size)").font(.system(size: 10, design: .monospaced)).foregroundStyle(Palette.inkSoft)
                    }
                    .padding(14)
                    .card()
                }

                SmallCaps(text: "Pruebas obligatorias")
                VStack(spacing: 0) {
                    ForEach(Array(tests.enumerated()), id: \.offset) { index, test in
                        HStack(alignment: .top, spacing: 10) {
                            Text(test.1 == "Sí" ? "✓" : "—")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(test.1 == "Sí" ? Color(red: 0.24, green: 0.42, blue: 0.21) : Palette.danger)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(test.0).font(.system(size: 12))
                                Text(test.2).font(.system(size: 10.5)).foregroundStyle(Palette.inkSoft)
                            }
                            Spacer()
                        }
                        .padding(12)
                        if index < tests.count - 1 {
                            Divider().overlay(Palette.line)
                        }
                    }
                }
                .card()

                Text("Photo AI Studio para iOS · \(ByteCountFormatter.string(fromByteCount: model.storageSize(), countStyle: .file)) en fotografías de este iPhone")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .screenBackground()
        .navigationTitle("Estado real")
        .navigationBarTitleDisplayMode(.inline)
    }
}
