//
//  VaultStore.swift
//  PhotoAIStudio
//
//  Almacenamiento privado dentro del contenedor de la app, aislado por cuenta.
//  Cada archivo se escribe con protección completa de datos: mientras el iPhone
//  está bloqueado, ni siquiera la app puede leerlo.
//

import Foundation
import UIKit

enum VaultError: LocalizedError {
    case accountNotFound
    case encodingFailed
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .accountNotFound: return "No se encontró la cuenta en este dispositivo."
        case .encodingFailed: return "No se pudo preparar los datos para guardarlos."
        case .writeFailed: return "No se pudo escribir en el almacenamiento privado."
        }
    }
}

final class VaultStore {
    static let shared = VaultStore()

    private let fileManager = FileManager.default
    private let root: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        root = base.appendingPathComponent("Vault", isDirectory: true)

        encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        createDirectory(at: root)
        excludeFromBackup(root)
    }

    // MARK: - Rutas

    private var accountsFile: URL { root.appendingPathComponent("accounts.json") }

    func accountDirectory(_ accountID: UUID) throws -> URL {
        let directory = root.appendingPathComponent(accountID.uuidString, isDirectory: true)
        try createProtectedDirectory(at: directory)
        return directory
    }

    func photosDirectory(_ accountID: UUID) throws -> URL {
        let directory = try accountDirectory(accountID).appendingPathComponent("photos", isDirectory: true)
        try createProtectedDirectory(at: directory)
        return directory
    }

    func thumbsDirectory(_ accountID: UUID) throws -> URL {
        let directory = try accountDirectory(accountID).appendingPathComponent("thumbs", isDirectory: true)
        try createProtectedDirectory(at: directory)
        return directory
    }

    func imageURL(accountID: UUID, name: String) throws -> URL {
        try photosDirectory(accountID).appendingPathComponent(name)
    }

    func thumbURL(accountID: UUID, name: String) throws -> URL {
        try thumbsDirectory(accountID).appendingPathComponent(name)
    }

    func imageData(accountID: UUID, name: String) throws -> Data {
        try Data(contentsOf: try imageURL(accountID: accountID, name: name))
    }

    func thumbData(accountID: UUID, name: String) -> Data? {
        guard let url = try? thumbURL(accountID: accountID, name: name) else { return nil }
        return try? Data(contentsOf: url)
    }

    func writeImage(_ data: Data, name: String, accountID: UUID) throws {
        try write(data, to: try imageURL(accountID: accountID, name: name))
    }

    func writeThumb(_ data: Data, name: String, accountID: UUID) throws {
        try write(data, to: try thumbURL(accountID: accountID, name: name))
    }

    func deletePhotoFiles(_ photo: PhotoAsset, accountID: UUID) {
        if let url = try? imageURL(accountID: accountID, name: photo.fileName) {
            try? fileManager.removeItem(at: url)
        }
        if let url = try? thumbURL(accountID: accountID, name: photo.thumbName) {
            try? fileManager.removeItem(at: url)
        }
    }

    // MARK: - Cuentas

    func accounts() -> [Account] {
        (try? readJSON([Account].self, from: accountsFile)) ?? []
    }

    func save(accounts: [Account]) throws {
        try writeJSON(accounts, to: accountsFile)
    }

    func account(withEmail email: String) -> Account? {
        let normalized = email.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return accounts().first { $0.email == normalized }
    }

    // MARK: - Proyectos, fotos y perfil

    func projects(accountID: UUID) -> [Project] {
        let url = (try? accountDirectory(accountID).appendingPathComponent("projects.json")) ?? URL(fileURLWithPath: "/dev/null")
        return (try? readJSON([Project].self, from: url)) ?? []
    }

    func save(projects: [Project], accountID: UUID) throws {
        let url = try accountDirectory(accountID).appendingPathComponent("projects.json")
        try writeJSON(projects, to: url)
    }

    func photos(accountID: UUID) -> [PhotoAsset] {
        let url = (try? accountDirectory(accountID).appendingPathComponent("photos.json")) ?? URL(fileURLWithPath: "/dev/null")
        return (try? readJSON([PhotoAsset].self, from: url)) ?? []
    }

    func save(photos: [PhotoAsset], accountID: UUID) throws {
        let url = try accountDirectory(accountID).appendingPathComponent("photos.json")
        try writeJSON(photos, to: url)
    }

    func profile(accountID: UUID) -> MasterProfile? {
        guard let url = try? accountDirectory(accountID).appendingPathComponent("profile.json") else { return nil }
        return try? readJSON(MasterProfile.self, from: url)
    }

    func save(profile: MasterProfile, accountID: UUID) throws {
        let url = try accountDirectory(accountID).appendingPathComponent("profile.json")
        try writeJSON(profile, to: url)
    }

    func deleteAccountData(_ accountID: UUID) {
        if let directory = try? accountDirectory(accountID) {
            try? fileManager.removeItem(at: directory)
        }
    }

    /// Espacio ocupado por las fotografías de una cuenta, en bytes.
    func storageSize(accountID: UUID) -> Int64 {
        guard let photos = try? photosDirectory(accountID) else { return 0 }
        let files = (try? fileManager.contentsOfDirectory(at: photos, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(Int64(0)) { total, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return total + Int64(size)
        }
    }

    // MARK: - Copia de seguridad

    func exportSnapshot(accountID: UUID) throws -> VaultSnapshot {
        guard let account = accounts().first(where: { $0.id == accountID }) else {
            throw VaultError.accountNotFound
        }
        let photoList = photos(accountID: accountID)
        var images: [String: Data] = [:]
        for photo in photoList {
            if let data = try? imageData(accountID: accountID, name: photo.fileName) {
                images[photo.fileName] = data
            }
            if let thumb = thumbData(accountID: accountID, name: photo.thumbName) {
                images[photo.thumbName] = thumb
            }
        }
        return VaultSnapshot(
            account: account,
            projects: projects(accountID: accountID),
            photos: photoList,
            profile: profile(accountID: accountID),
            images: images,
            exportedAt: Date()
        )
    }

    func restore(_ snapshot: VaultSnapshot, into accountID: UUID) throws {
        var existingProjects = projects(accountID: accountID)
        for project in snapshot.projects where !existingProjects.contains(where: { $0.name == project.name }) {
            existingProjects.append(Project(name: project.name))
        }
        try save(projects: existingProjects, accountID: accountID)

        var existingPhotos = photos(accountID: accountID)
        var idMap: [UUID: UUID] = [:]
        for photo in snapshot.photos {
            guard let data = snapshot.images[photo.fileName] else { continue }
            let newID = UUID()
            idMap[photo.id] = newID
            let fileName = "\(newID.uuidString).jpg"
            let thumbName = "\(newID.uuidString)_thumb.jpg"
            try writeImage(data, name: fileName, accountID: accountID)
            if let thumb = snapshot.images[photo.thumbName] {
                try writeThumb(thumb, name: thumbName, accountID: accountID)
            } else if let image = UIImage(data: data), let thumb = PhotoIO.thumbnailJPEG(from: image, maxSide: 480) {
                try writeThumb(thumb, name: thumbName, accountID: accountID)
            }
            var copy = photo
            copy.id = newID
            copy.fileName = fileName
            copy.thumbName = thumbName
            copy.rootID = idMap[photo.rootID] ?? newID
            copy.parentID = photo.parentID.flatMap { idMap[$0] }
            existingPhotos.append(copy)
        }
        try save(photos: existingPhotos, accountID: accountID)

        if var profile = snapshot.profile {
            profile.referenceIDs = profile.referenceIDs.compactMap { idMap[$0] }
            try save(profile: profile, accountID: accountID)
        }
    }

    // MARK: - Utilidades

    private func createDirectory(at url: URL) {
        try? fileManager.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )
    }

    private func createProtectedDirectory(at url: URL) throws {
        try fileManager.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )
    }

    private func excludeFromBackup(_ url: URL) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = url
        try? mutable.setResourceValues(values)
    }

    private func write(_ data: Data, to url: URL) throws {
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
        } catch {
            throw VaultError.writeFailed
        }
    }

    private func writeJSON<T: Encodable>(_ value: T, to url: URL) throws {
        guard let data = try? encoder.encode(value) else { throw VaultError.encodingFailed }
        try write(data, to: url)
    }

    private func readJSON<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        let data = try Data(contentsOf: url)
        return try decoder.decode(type, from: data)
    }
}

struct VaultSnapshot: Codable {
    var account: Account
    var projects: [Project]
    var photos: [PhotoAsset]
    var profile: MasterProfile?
    var images: [String: Data]
    var exportedAt: Date
}
