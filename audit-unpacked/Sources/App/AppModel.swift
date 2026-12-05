//
//  AppModel.swift
//  PhotoAIStudio
//
//  Coordinador de la aplicación: sesión, biblioteca, Perfil Maestro y copias.
//  Toda la lógica pesada se ejecuta fuera del hilo principal y nunca sale del iPhone.
//

import Foundation
import UIKit

enum AppError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    enum Boot {
        case loading
        case welcome
        case locked
        case ready
    }

    @Published var boot: Boot = .loading
    @Published var accounts: [Account] = []
    @Published var currentAccount: Account?
    @Published var photos: [PhotoAsset] = []
    @Published var projects: [Project] = []
    @Published var profile: MasterProfile?
    @Published var busy: String?
    @Published var errorMessage: String?

    private let vault = VaultStore.shared

    init() {
        bootstrap()
    }

    // MARK: - Sesión

    func bootstrap() {
        accounts = vault.accounts().sorted { $0.createdAt < $1.createdAt }
        boot = accounts.isEmpty ? .welcome : .locked
    }

    func register(name: String, email: String, password: String) async throws {
        let cleanEmail = email.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanEmail.contains("@") else { throw AppError.message("Escribe un correo válido.") }
        guard password.count >= 8 else { throw AppError.message("La contraseña debe tener al menos 8 caracteres.") }
        guard name.trimmingCharacters(in: .whitespaces).count >= 2 else { throw AppError.message("Escribe tu nombre.") }
        guard vault.account(withEmail: cleanEmail) == nil else {
            throw AppError.message("Ya existe una cuenta con este correo en este iPhone.")
        }

        busy = "Creando cuenta cifrada…"
        defer { busy = nil }

        let salt = PasswordHasher.makeSalt()
        let iterations = PasswordHasher.defaultIterations
        let verifier = PasswordHasher.derive(password: password, salt: salt, iterations: iterations)
        let account = Account(
            id: UUID(),
            email: cleanEmail,
            name: name.trimmingCharacters(in: .whitespaces),
            salt: salt,
            iterations: iterations,
            createdAt: Date()
        )

        try Keychain.save(verifier, for: account.id.uuidString)
        var list = vault.accounts()
        list.append(account)
        try vault.save(accounts: list)

        currentAccount = account
        try vault.save(profile: MasterProfile.empty(), accountID: account.id)
        loadData()
        boot = .ready
    }

    func signIn(email: String, password: String) async throws {
        let cleanEmail = email.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard let account = vault.account(withEmail: cleanEmail) else {
            throw AppError.message("No hay ninguna cuenta con ese correo en este iPhone.")
        }
        guard let stored = Keychain.read(for: account.id.uuidString) else {
            throw AppError.message("La credencial de esta cuenta no está en el Llavero. Restaura una copia o crea otra cuenta.")
        }
        let candidate = PasswordHasher.derive(password: password, salt: account.salt, iterations: account.iterations)
        guard PasswordHasher.matches(candidate, stored) else {
            throw AppError.message("La contraseña no es correcta.")
        }
        currentAccount = account
        loadData()
        boot = .ready
    }

    func unlock(_ account: Account, password: String) async -> Bool {
        guard let stored = Keychain.read(for: account.id.uuidString) else { return false }
        let candidate = PasswordHasher.derive(password: password, salt: account.salt, iterations: account.iterations)
        guard PasswordHasher.matches(candidate, stored) else { return false }
        currentAccount = account
        loadData()
        boot = .ready
        return true
    }

    func lock() {
        currentAccount = nil
        photos = []
        projects = []
        profile = nil
        accounts = vault.accounts()
        boot = accounts.isEmpty ? .welcome : .locked
    }

    func signOut() {
        lock()
    }

    // MARK: - Datos

    func loadData() {
        guard let account = currentAccount else { return }
        photos = vault.photos(accountID: account.id).sorted { $0.createdAt > $1.createdAt }
        projects = vault.projects(accountID: account.id).sorted { $0.updatedAt > $1.updatedAt }
        profile = vault.profile(accountID: account.id) ?? MasterProfile.empty()
    }

    private func persistPhotos() throws {
        guard let account = currentAccount else { throw AppError.message("Sesión no iniciada.") }
        try vault.save(photos: photos, accountID: account.id)
    }

    private func persistProjects() throws {
        guard let account = currentAccount else { throw AppError.message("Sesión no iniciada.") }
        try vault.save(projects: projects, accountID: account.id)
    }

    private func persistProfile() throws {
        guard let account = currentAccount, let profile else { return }
        try vault.save(profile: profile, accountID: account.id)
    }

    func imageData(for photo: PhotoAsset) -> Data? {
        guard let account = currentAccount else { return nil }
        return try? vault.imageData(accountID: account.id, name: photo.fileName)
    }

    func thumbData(for photo: PhotoAsset) -> Data? {
        guard let account = currentAccount else { return nil }
        return vault.thumbData(accountID: account.id, name: photo.thumbName)
    }

    func image(for photo: PhotoAsset) -> UIImage? {
        guard let data = imageData(for: photo) else { return nil }
        return PhotoIO.decode(data)
    }

    func storageSize() -> Int64 {
        guard let account = currentAccount else { return 0 }
        return vault.storageSize(accountID: account.id)
    }

    var libraryPhotos: [PhotoAsset] {
        photos.filter { $0.role != .reference }
    }

    var references: [PhotoAsset] {
        photos.filter { $0.role == .reference }
    }

    func photos(inProject id: UUID) -> [PhotoAsset] {
        libraryPhotos.filter { $0.projectID == id }
    }

    func lineage(of photo: PhotoAsset) -> [PhotoAsset] {
        var chain: [PhotoAsset] = []
        var current: PhotoAsset? = photo
        while let item = current {
            chain.insert(item, at: 0)
            current = item.parentID.flatMap { parent in photos.first { $0.id == parent } }
        }
        return chain
    }

    // MARK: - Biblioteca

    @discardableResult
    func importPhotos(dataList: [Data], projectID: UUID? = nil, role: PhotoRole = .original) throws -> [PhotoAsset] {
        guard let account = currentAccount else { throw AppError.message("Sesión no iniciada.") }
        var created: [PhotoAsset] = []

        for data in dataList {
            guard let image = PhotoIO.decode(data) else { continue }
            let id = UUID()
            let fileName = "\(id.uuidString).original"
            let thumbName = "\(id.uuidString)_thumb.jpg"
            try vault.writeImage(data, name: fileName, accountID: account.id)
            if let thumb = PhotoIO.thumbnailJPEG(from: image, maxSide: 480) {
                try vault.writeThumb(thumb, name: thumbName, accountID: account.id)
            }
            let asset = PhotoAsset(
                id: id,
                projectID: projectID,
                role: role,
                parentID: nil,
                rootID: id,
                fileName: fileName,
                thumbName: thumbName,
                width: Int(image.size.width),
                height: Int(image.size.height),
                createdAt: Date(),
                title: role == .reference ? "Referencia \(references.count + 1)" : "Fotografía \(libraryPhotos.count + 1)",
                favorite: false,
                module: role == .reference ? "perfil maestro" : "importación",
                ops: nil,
                profileVersion: nil,
                engine: "original",
                notices: ["Original protegido: nunca se sobrescribe."],
                faceCount: 0,
                durationMS: 0
            )
            created.append(asset)
        }

        photos.insert(contentsOf: created, at: 0)
        try persistPhotos()
        return created
    }

    @discardableResult
    func saveVersion(
        parent: PhotoAsset,
        image: UIImage,
        ops: EditOps,
        module: String,
        title: String? = nil,
        notices: [String],
        faceCount: Int,
        durationMS: Int
    ) throws -> PhotoAsset {
        guard let account = currentAccount else { throw AppError.message("Sesión no iniciada.") }
        guard let data = PhotoIO.jpeg(image) else { throw AppError.message("No se pudo guardar la imagen.") }

        let id = UUID()
        let fileName = "\(id.uuidString).jpg"
        let thumbName = "\(id.uuidString)_thumb.jpg"
        try vault.writeImage(data, name: fileName, accountID: account.id)
        if let thumb = PhotoIO.thumbnailJPEG(from: image, maxSide: 480) {
            try vault.writeThumb(thumb, name: thumbName, accountID: account.id)
        }

        let version = PhotoAsset(
            id: id,
            projectID: parent.projectID,
            role: .version,
            parentID: parent.id,
            rootID: parent.rootID,
            fileName: fileName,
            thumbName: thumbName,
            width: Int(image.size.width),
            height: Int(image.size.height),
            createdAt: Date(),
            title: title ?? "\(parent.title) · \(module)",
            favorite: false,
            module: module,
            ops: ops,
            profileVersion: profile?.version,
            engine: "Core Image",
            notices: notices,
            faceCount: faceCount,
            durationMS: durationMS
        )
        photos.insert(version, at: 0)
        try persistPhotos()

        if let projectID = parent.projectID, let index = projects.firstIndex(where: { $0.id == projectID }) {
            projects[index].updatedAt = Date()
            if projects[index].coverID == nil { projects[index].coverID = version.id }
            try persistProjects()
        }
        return version
    }

    func toggleFavorite(_ photo: PhotoAsset) {
        guard let index = photos.firstIndex(where: { $0.id == photo.id }) else { return }
        photos[index].favorite.toggle()
        try? persistPhotos()
    }

    func renamePhoto(_ photo: PhotoAsset, title: String) {
        guard let index = photos.firstIndex(where: { $0.id == photo.id }), !title.isEmpty else { return }
        photos[index].title = title
        try? persistPhotos()
    }

    func deletePhotoTree(_ photo: PhotoAsset) {
        guard let account = currentAccount else { return }
        var doomed = Set<UUID>([photo.id])
        var changed = true
        while changed {
            changed = false
            for item in photos where item.parentID != nil && doomed.contains(item.parentID!) && !doomed.contains(item.id) {
                doomed.insert(item.id)
                changed = true
            }
        }
        for item in photos where doomed.contains(item.id) {
            vault.deletePhotoFiles(item, accountID: account.id)
        }
        photos.removeAll { doomed.contains($0.id) }
        if var profile {
            let remaining = profile.referenceIDs.filter { !doomed.contains($0) }
            if remaining.count != profile.referenceIDs.count {
                profile.referenceIDs = remaining
                self.profile = profile
                try? persistProfile()
            }
        }
        try? persistPhotos()
    }

    // MARK: - Proyectos

    @discardableResult
    func createProject(name: String) throws -> Project {
        let project = Project(name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Proyecto sin título" : name)
        projects.insert(project, at: 0)
        try persistProjects()
        return project
    }

    func renameProject(_ project: Project, name: String) {
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }
        projects[index].name = name
        projects[index].updatedAt = Date()
        try? persistProjects()
    }

    func deleteProject(_ project: Project) {
        guard let account = currentAccount else { return }
        for item in photos where item.projectID == project.id {
            vault.deletePhotoFiles(item, accountID: account.id)
        }
        photos.removeAll { $0.projectID == project.id }
        projects.removeAll { $0.id == project.id }
        try? persistPhotos()
        try? persistProjects()
    }

    // MARK: - Perfil Maestro

    func addReferences(dataList: [Data]) async throws {
        guard currentAccount != nil else { throw AppError.message("Sesión no iniciada.") }
        busy = "Analizando referencias en el dispositivo…"
        defer { busy = nil }

        let created = try importPhotos(dataList: dataList, projectID: nil, role: .reference)
        var analyses: [ReferenceAnalysis] = []

        for asset in created {
            guard let image = image(for: asset),
                  let working = PhotoIO.cgImage(PhotoIO.downscale(image, maxSide: 1600)) else { continue }
            let analysis = await Task.detached(priority: .userInitiated) {
                MasterProfileService.analyze(image: UIImage(cgImage: working))
            }.value
            analyses.append(analysis)
            if let index = photos.firstIndex(where: { $0.id == asset.id }) {
                photos[index].faceCount = analysis.faces
                photos[index].notices = analysis.detected
                    ? ["Análisis local con Vision en el dispositivo."]
                    : ["No se detectó un rostro claro en esta referencia."]
            }
        }
        try? persistPhotos()

        var merged = MasterProfileService.merge(analyses)
        var profile = self.profile ?? MasterProfile.empty()
        for index in merged.indices {
            if let edited = profile.traits.first(where: { $0.key == merged[index].key && $0.editedByUser }) {
                merged[index].value = edited.value
                merged[index].source = edited.source
                merged[index].editedByUser = true
            }
        }
        profile.traits = merged
        profile.referenceIDs.append(contentsOf: created.map { $0.id })
        profile.version += 1
        profile.sources += analyses.filter { $0.detected }.count
        profile.updatedAt = Date()
        profile.confirmedAt = nil
        self.profile = profile
        try persistProfile()
    }

    func reanalyze() async {
        guard let profile, !profile.referenceIDs.isEmpty else { return }
        busy = "Reanalizando el Perfil Maestro…"
        defer { busy = nil }

        var analyses: [ReferenceAnalysis] = []
        for id in profile.referenceIDs {
            guard let asset = photos.first(where: { $0.id == id }),
                  let image = image(for: asset),
                  let cgImage = PhotoIO.cgImage(PhotoIO.downscale(image, maxSide: 1600)) else { continue }
            let analysis = await Task.detached(priority: .userInitiated) {
                MasterProfileService.analyze(image: UIImage(cgImage: cgImage))
            }.value
            analyses.append(analysis)
        }

        var merged = MasterProfileService.merge(analyses)
        var updated = profile
        for index in merged.indices {
            if let edited = profile.traits.first(where: { $0.key == merged[index].key && $0.editedByUser }) {
                merged[index].value = edited.value
                merged[index].source = edited.source
                merged[index].editedByUser = true
            }
        }
        updated.traits = merged
        updated.version += 1
        updated.updatedAt = Date()
        updated.confirmedAt = nil
        updated.sources = analyses.filter { $0.detected }.count
        self.profile = updated
        try? persistProfile()
    }

    func removeReference(_ asset: PhotoAsset) {
        deletePhotoTree(asset)
        if var profile {
            profile.referenceIDs.removeAll { $0 == asset.id }
            profile.version += 1
            profile.updatedAt = Date()
            profile.confirmedAt = nil
            self.profile = profile
            try? persistProfile()
        }
    }

    func updateTrait(_ trait: Trait, value: String, source: TraitSource) {
        guard var profile, let index = profile.traits.firstIndex(where: { $0.key == trait.key }) else { return }
        profile.traits[index].value = value
        profile.traits[index].source = source
        profile.traits[index].confidence = source == .unknown ? 0 : 1
        profile.traits[index].editedByUser = true
        profile.version += 1
        profile.updatedAt = Date()
        profile.confirmedAt = nil
        self.profile = profile
        try? persistProfile()
    }

    func confirmProfile() {
        guard var profile else { return }
        profile.confirmedAt = Date()
        profile.updatedAt = Date()
        self.profile = profile
        try? persistProfile()
    }

    // MARK: - Copias de seguridad

    func makeBackupFile(passphrase: String) throws -> URL {
        guard let account = currentAccount else { throw AppError.message("Sesión no iniciada.") }
        guard passphrase.count >= 8 else { throw AppError.message("Usa al menos 8 caracteres para la contraseña de la copia.") }

        let snapshot = try vault.exportSnapshot(accountID: account.id)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let plain = try encoder.encode(snapshot)
        let sealed = try BackupCipher.seal(plain, passphrase: passphrase)

        let name = "PhotoAIStudio-\(Date().formatted(.iso8601.year().month().day())).pasbackup"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try sealed.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    /// Copia temporal de la fotografía para compartirla o guardarla en Fotos.
    func exportFile(for photo: PhotoAsset) throws -> URL {
        guard let data = imageData(for: photo) else { throw AppError.message("No se pudo leer la fotografía.") }
        let name = photo.title
            .folding(options: .diacriticInsensitive, locale: .current)
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name.isEmpty ? photo.id.uuidString : name).jpg")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    func restoreBackup(data: Data, passphrase: String) throws {
        guard let account = currentAccount else { throw AppError.message("Sesión no iniciada.") }
        let plain = try BackupCipher.open(data, passphrase: passphrase)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let snapshot = try decoder.decode(VaultSnapshot.self, from: plain)
        try vault.restore(snapshot, into: account.id)
        loadData()
    }
}
