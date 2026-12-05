//
//  LibraryView.swift
//  PhotoAIStudio
//

import SwiftUI
import PhotosUI

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all, favorites, originals, versions

    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "Todas"
        case .favorites: return "Favoritas"
        case .originals: return "Originales"
        case .versions: return "Editadas"
        }
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            LibraryView()
                .tabItem { Label("Biblioteca", systemImage: "photo.on.rectangle.angled") }
            StudioView()
                .tabItem { Label("Estudio", systemImage: "sparkles") }
            AssistantView()
                .tabItem { Label("Asistente", systemImage: "paperplane") }
            MasterProfileView()
                .tabItem { Label("Perfil", systemImage: "person.crop.circle") }
            SettingsView()
                .tabItem { Label("Ajustes", systemImage: "slider.horizontal.3") }
        }
        .tint(Palette.gold)
    }
}

struct LibraryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var filter: LibraryFilter = .all
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showNewProject = false
    @State private var newProjectName = ""
    @State private var path = NavigationPath()

    private var filtered: [PhotoAsset] {
        switch filter {
        case .all: return model.libraryPhotos
        case .favorites: return model.libraryPhotos.filter { $0.favorite }
        case .originals: return model.libraryPhotos.filter { $0.role == .original }
        case .versions: return model.libraryPhotos.filter { $0.role == .version }
        }
    }

    private var originalsCount: Int { model.libraryPhotos.filter { $0.role == .original }.count }
    private var versionsCount: Int { model.libraryPhotos.filter { $0.role == .version }.count }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    profileCard
                    projects
                    filterControl
                    grid
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .screenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: PhotoAsset.self) { photo in
                PhotoDetailView(photo: photo)
            }
            .navigationDestination(for: Project.self) { project in
                ProjectView(project: project)
            }
            .sheet(isPresented: $showNewProject) { newProjectSheet }
            .onChange(of: pickerItems) { _, items in
                Task { await importSelection(items) }
            }
        }
    }

    // MARK: - Secciones

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                SmallCaps(text: "Photo AI Studio")
                Text(model.currentAccount?.name.isEmpty == false ? "Hola, \(model.currentAccount!.name)" : "Biblioteca")
                    .font(.display(28))
                    .foregroundStyle(Palette.ink)
                HStack(spacing: 6) {
                    chip("\(originalsCount) \(originalsCount == 1 ? "original" : "originales")")
                    chip("\(versionsCount) \(versionsCount == 1 ? "versión" : "versiones")")
                    chip("\(model.projects.count) proyectos")
                }
            }
            Spacer()
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 42, height: 42)
                    .background(Palette.warm)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Palette.line))
            }
        }
        .padding(.top, 12)
    }

    private var profileCard: some View {
        NavigationLink {
            MasterProfileView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(Palette.champagne)
                    .frame(width: 54, height: 54)
                    .background(Palette.ivory)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Palette.champagne.opacity(0.5)))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("Perfil Maestro").font(.display(18)).foregroundStyle(Palette.ink)
                        Text(profileState)
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(1)
                            .foregroundStyle(Palette.gold)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Palette.champagne.opacity(0.16))
                            .clipShape(Capsule())
                    }
                    Text(profileSubtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(16)
            .card()
        }
        .buttonStyle(.plain)
    }

    private var profileState: String {
        if model.profile?.confirmedAt != nil { return "CONFIRMADO" }
        return (model.profile?.referenceIDs.isEmpty ?? true) ? "VACÍO" : "REVÍSALO"
    }

    private var profileSubtitle: String {
        let count = model.profile?.referenceIDs.count ?? 0
        if count > 0 {
            return "Versión \(model.profile?.version ?? 1) · \(count) referencias · análisis local con Vision"
        }
        return "Añade varias fotos tuyas para que la IA conozca tu identidad visual."
    }

    private var projects: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SmallCaps(text: "Proyectos")
                Spacer()
                Button("Nuevo") { showNewProject = true }
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.gold)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    Button {
                        showNewProject = true
                    } label: {
                        VStack(alignment: .leading) {
                            Image(systemName: "plus").foregroundStyle(Palette.champagne)
                            Spacer()
                            Text("Crear proyecto")
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.inkSoft)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(12)
                        .frame(width: 130, height: 112, alignment: .leading)
                        .background(Palette.warm.opacity(0.6))
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Palette.nudeDeep, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        )
                    }
                    .buttonStyle(.plain)

                    ForEach(model.projects) { project in
                        NavigationLink(value: project) {
                            ProjectCard(project: project)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var filterControl: some View {
        HStack(spacing: 6) {
            ForEach(LibraryFilter.allCases) { option in
                Button(option.title) { filter = option }
                    .font(.system(size: 12))
                    .foregroundStyle(filter == option ? Palette.ivory : Palette.inkSoft)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(filter == option ? Palette.ink : Palette.warm)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(filter == option ? Color.clear : Palette.line))
            }
        }
    }

    private var grid: some View {
        Group {
            if filtered.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(Palette.champagne)
                        .frame(width: 64, height: 64)
                        .background(Palette.warm)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Palette.line))
                    Text("Tu biblioteca está vacía").font(.display(20))
                    Text("Importa una fotografía del carrete. Guardaremos el original intacto y trabajaremos siempre sobre copias.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(.center)
                    PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
                        Text("Importar fotografía")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Palette.ivory)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(Palette.ink)
                            .clipShape(Capsule())
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .card()
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(filtered) { photo in
                        NavigationLink(value: photo) {
                            PhotoTile(photo: photo)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var newProjectSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                SmallCaps(text: "Nuevo proyecto")
                TextField("Editorial otoño, retratos familia…", text: $newProjectName)
                    .padding()
                    .background(Palette.warm)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.line))
                Text("Los proyectos agrupan fotografías y versiones. Las fotos se pueden añadir al crear el proyecto o después.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
                Button("Crear proyecto") {
                    if let project = try? model.createProject(name: newProjectName) {
                        newProjectName = ""
                        showNewProject = false
                        path.append(project)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                Spacer()
            }
            .padding(20)
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { showNewProject = false }
                }
            }
        }
        .presentationDetents([.height(320)])
    }

    // MARK: - Utilidades

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(Palette.inkSoft)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Palette.warm)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Palette.line))
    }

    private func importSelection(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        var datas: [Data] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                datas.append(data)
            }
        }
        pickerItems = []
        guard !datas.isEmpty else { return }
        do {
            _ = try model.importPhotos(dataList: datas)
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Piezas de la biblioteca

struct PhotoTile: View {
    let photo: PhotoAsset

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            PhotoThumbnail(photo: photo)
                .aspectRatio(3.0 / 4.0, contentMode: .fill)
                .frame(maxWidth: .infinity)
                .clipped()
            LinearGradient(colors: [.clear, Palette.ink.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 2) {
                Text(photo.title).font(.system(size: 11, weight: .medium)).lineLimit(1)
                Text(photo.role == .original ? "ORIGINAL" : photo.module.uppercased())
                    .font(.system(size: 9))
                    .tracking(1)
                    .opacity(0.75)
            }
            .foregroundStyle(Palette.ivory)
            .padding(9)

            if photo.favorite {
                Image(systemName: "star.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.gold)
                    .padding(6)
                    .background(Palette.ivory.opacity(0.9))
                    .clipShape(Circle())
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct PhotoThumbnail: View {
    let photo: PhotoAsset
    @EnvironmentObject private var model: AppModel
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Palette.nude.opacity(0.45)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
        }
        .task(id: photo.id) {
            if let data = model.thumbData(for: photo) {
                image = UIImage(data: data)
            }
        }
    }
}

struct ProjectCard: View {
    let project: Project
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let photos = model.photos(inProject: project.id)
        ZStack(alignment: .bottomLeading) {
            if let cover = photos.first(where: { $0.id == project.coverID }) ?? photos.first {
                PhotoThumbnail(photo: cover)
            } else {
                LinearGradient(colors: [Palette.warm, Palette.nude.opacity(0.7)], startPoint: .top, endPoint: .bottom)
            }
            LinearGradient(colors: [.clear, Palette.ink.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 3) {
                Text(project.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text("\(photos.count) \(photos.count == 1 ? "foto" : "fotos")")
                    .font(.system(size: 9))
                    .tracking(1)
                    .opacity(0.7)
            }
            .foregroundStyle(Palette.ivory)
            .padding(10)
        }
        .frame(width: 130, height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Palette.line, lineWidth: 1))
    }
}

// MARK: - Proyecto

struct ProjectView: View {
    @EnvironmentObject private var model: AppModel
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showRename = false
    @State private var name = ""
    @State private var showDelete = false

    let project: Project

    var body: some View {
        let current = model.projects.first { $0.id == project.id } ?? project
        let photos = model.photos(inProject: project.id)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
                    Text("Añadir fotografías")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.ivory)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Palette.ink)
                        .clipShape(Capsule())
                }

                if photos.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "folder").font(.system(size: 24)).foregroundStyle(Palette.champagne)
                        Text("Proyecto vacío").font(.display(19))
                        Text("Añade fotografías. Los originales se conservan intactos y cada edición se guarda como versión nueva.")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.inkSoft)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(24)
                    .card()
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(photos) { photo in
                            NavigationLink(value: photo) { PhotoTile(photo: photo) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle(current.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Renombrar") {
                        name = current.name
                        showRename = true
                    }
                    Button("Borrar proyecto", role: .destructive) { showDelete = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showRename) {
            NavigationStack {
                VStack(spacing: 16) {
                    TextField("Nombre", text: $name)
                        .padding()
                        .background(Palette.warm)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.line))
                    Button("Guardar") {
                        model.renameProject(current, name: name)
                        showRename = false
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Spacer()
                }
                .padding(20)
                .screenBackground()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cerrar") { showRename = false }
                    }
                }
            }
            .presentationDetents([.height(240)])
        }
        .confirmationDialog("¿Borrar el proyecto y sus fotografías de este iPhone?", isPresented: $showDelete, titleVisibility: .visible) {
            Button("Borrar proyecto", role: .destructive) { model.deleteProject(current) }
            Button("Cancelar", role: .cancel) {}
        }
        .onChange(of: pickerItems) { _, items in
            Task {
                var datas: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) { datas.append(data) }
                }
                pickerItems = []
                guard !datas.isEmpty else { return }
                try? model.importPhotos(dataList: datas, projectID: project.id)
            }
        }
    }
}
