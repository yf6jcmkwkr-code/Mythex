//
//  MasterProfileView.swift
//  PhotoAIStudio
//
//  El núcleo: un único perfil por cuenta, persistente y compartido por todos los módulos.
//

import SwiftUI
import PhotosUI

struct MasterProfileView: View {
    @EnvironmentObject private var model: AppModel
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var editing: Trait?
    @State private var deleting: PhotoAsset?
    @State private var filter: TraitGroup?

    private var profile: MasterProfile { model.profile ?? MasterProfile.empty() }
    private var groups: [(TraitGroup, [Trait])] {
        TraitGroup.allCases.compactMap { group in
            let traits = profile.traits.filter { $0.group == group }
            return traits.isEmpty ? nil : (group, traits)
        }
    }

    private var observedCount: Int { profile.traits.filter { $0.source == .observed && $0.value != "No determinable" }.count }
    private var estimatedCount: Int { profile.traits.filter { $0.source == .estimated }.count }
    private var unknownCount: Int { profile.traits.filter { $0.source == .unknown }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    intro
                    references
                    analysis
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .screenBackground()
            .navigationTitle("Perfil Maestro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images) {
                        Image(systemName: "plus").font(.system(size: 15, weight: .medium))
                    }
                }
            }
            .task(id: pickerItems) { await importReferences() }
            .sheet(item: $editing) { trait in
                TraitEditor(trait: trait) { value, source in
                    model.updateTrait(trait, value: value, source: source)
                    editing = nil
                }
                .presentationDetents([.medium])
            }
            .confirmationDialog("¿Quitar esta referencia del perfil?", isPresented: Binding(
                get: { deleting != nil },
                set: { if !$0 { deleting = nil } }
            ), titleVisibility: .visible) {
                Button("Quitar del perfil", role: .destructive) {
                    if let deleting { model.removeReference(deleting) }
                    deleting = nil
                }
                Button("Cancelar", role: .cancel) { deleting = nil }
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(Palette.champagne)
                    .frame(width: 38, height: 38)
                    .background(Palette.ivory)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Palette.champagne.opacity(0.5)))
                VStack(alignment: .leading, spacing: 6) {
                    Text("El Perfil Maestro es el núcleo de Photo AI Studio: un único perfil por cuenta, persistente, que todos los módulos consultan antes de editar.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Palette.ink)
                    Text("El análisis se ejecuta en tu iPhone con Vision. Ninguna referencia se envía a un servidor y no se usa para entrenar modelos.")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            HStack(spacing: 6) {
                badge("\(observedCount) observados", color: Color(red: 0.24, green: 0.42, blue: 0.21))
                badge("\(estimatedCount) estimados", color: Palette.gold)
                badge("\(unknownCount) no determinables", color: Palette.inkSoft)
                if profile.confirmedAt != nil { badge("confirmado", color: Palette.gold) }
            }
        }
        .padding(16)
        .card()
    }

    private var references: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SmallCaps(text: "Referencias (\(profile.referenceIDs.count))")
                Spacer()
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images) {
                    Text("Añadir").font(.system(size: 12)).foregroundStyle(Palette.gold)
                }
            }

            if model.references.isEmpty {
                VStack(spacing: 10) {
                    Text("Aún sin referencias").font(.display(19))
                    Text("Añade entre 4 y 10 fotografías tuyas: de frente, tres cuartos y perfil, con distinta luz y expresión.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(.center)
                    PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images) {
                        Text("Elegir fotografías")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Palette.ivory)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(Palette.ink)
                            .clipShape(Capsule())
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .card()
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(model.references) { reference in
                        ZStack(alignment: .topTrailing) {
                            PhotoThumbnail(photo: reference)
                                .aspectRatio(3.0 / 4.0, contentMode: .fill)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Button {
                                deleting = reference
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Palette.ivory)
                                    .padding(5)
                                    .background(Palette.ink.opacity(0.65))
                                    .clipShape(Circle())
                            }
                            .padding(5)
                            .overlay(alignment: .topLeading) {
                                Text(reference.faceCount > 0 ? "ROSTRO" : "SIN ROSTRO")
                                    .font(.system(size: 8, weight: .semibold))
                                    .tracking(0.8)
                                    .foregroundStyle(Palette.ivory)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Palette.ink.opacity(0.55))
                                    .clipShape(Capsule())
                                    .padding(5)
                            }
                        }
                    }
                }
                Text("Consejo editorial: incluye una foto con luz natural suave, una con sombra lateral y una de perfil. Evita filtros fuertes.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.inkSoft)
            }
        }
    }

    private var analysis: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SmallCaps(text: "Análisis")
                Spacer()
                Button(profile.referenceIDs.isEmpty ? "Reanalizar" : "Reanalizar") {
                    Task { await model.reanalyze() }
                }
                .font(.system(size: 12))
                .foregroundStyle(Palette.gold)
                .disabled(profile.referenceIDs.isEmpty)
            }

            if profile.referenceIDs.isEmpty {
                Text("Sin referencias no hay análisis. Todas las categorías aparecen como «no determinable» hasta que añadas fotografías.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
                    .padding(16)
                    .card()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Button("Todo") { filter = nil }
                            .font(.system(size: 11.5))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(filter == nil ? Palette.ink : Palette.warm)
                            .foregroundStyle(filter == nil ? Palette.ivory : Palette.inkSoft)
                            .clipShape(Capsule())
                        ForEach(groups, id: \.0) { group, _ in
                            Button(group.title) { filter = group }
                                .font(.system(size: 11.5))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(filter == group ? Palette.ink : Palette.warm)
                                .foregroundStyle(filter == group ? Palette.ivory : Palette.inkSoft)
                                .clipShape(Capsule())
                        }
                    }
                }

                ForEach(groups.filter { filter == nil || $0.0 == filter }, id: \.0) { group, traits in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(group.title).font(.display(16))
                            Spacer()
                            Text("\(traits.count) rasgos")
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.inkSoft)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        Divider().overlay(Palette.line)
                        ForEach(traits) { trait in
                            Button {
                                editing = trait
                            } label: {
                                HStack(alignment: .top, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(trait.label).font(.system(size: 12.5))
                                            TraitBadge(source: trait.source)
                                            if trait.editedByUser {
                                                Text("CORREGIDO").font(.system(size: 8, weight: .semibold)).foregroundStyle(Palette.gold)
                                            }
                                        }
                                        Text(trait.value)
                                            .font(.system(size: 13))
                                            .foregroundStyle(trait.source == .unknown ? Palette.inkSoft : Palette.ink)
                                        if let detail = trait.detail {
                                            Text(detail)
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(Palette.inkSoft)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Palette.inkSoft)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                            }
                            .buttonStyle(.plain)
                            if trait.key != traits.last?.key {
                                Divider().overlay(Palette.line).padding(.leading, 14)
                            }
                        }
                    }
                    .card()
                }

                Group {
                    if profile.confirmedAt == nil {
                        Button("Confirmar el perfil") { model.confirmProfile() }
                            .buttonStyle(PrimaryButtonStyle())
                    } else {
                        Button("Perfil confirmado · volver a confirmar") { model.confirmProfile() }
                            .buttonStyle(OutlineButtonStyle())
                    }
                }
                .padding(.top, 4)

                Text("Distinguimos siempre tres orígenes: observado (medido sobre la imagen), estimado por IA (deducido, puede fallar) y no determinable (requiere otro tipo de foto o un modelo que no está integrado).")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.inkSoft)
            }
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text.uppercased())
            .font(.system(size: 8.5, weight: .semibold))
            .tracking(0.7)
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Palette.ivory)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Palette.line))
    }

    private func importReferences() async {
        guard !pickerItems.isEmpty else { return }
        var datas: [Data] = []
        for item in pickerItems {
            if let data = try? await item.loadTransferable(type: Data.self) { datas.append(data) }
        }
        pickerItems = []
        guard !datas.isEmpty else { return }
        do {
            try await model.addReferences(dataList: datas)
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Corrección de rasgos

struct TraitEditor: View {
    let trait: Trait
    var onSave: (String, TraitSource) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var value: String
    @State private var source: TraitSource

    init(trait: Trait, onSave: @escaping (String, TraitSource) -> Void) {
        self.trait = trait
        self.onSave = onSave
        _value = State(initialValue: trait.source == .unknown ? "" : trait.value)
        _source = State(initialValue: trait.source == .unknown ? .observed : trait.source)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Tu corrección queda marcada como revisada por ti y prevalece sobre la estimación automática.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
                TextField("Valor", text: $value)
                    .padding()
                    .background(Palette.warm)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.line))
                Picker("Origen", selection: $source) {
                    Text("Observado").tag(TraitSource.observed)
                    Text("Estimado").tag(TraitSource.estimated)
                    Text("No determinable").tag(TraitSource.unknown)
                }
                .pickerStyle(.segmented)

                if let detail = trait.detail {
                    Text("Base del análisis: \(detail)")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.inkSoft)
                }

                Button("Guardar corrección") {
                    onSave(value.isEmpty ? "No determinable" : value, value.isEmpty ? .unknown : source)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())

                Spacer()
            }
            .padding(20)
            .screenBackground()
            .navigationTitle(trait.label)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
