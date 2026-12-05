//
//  BackupCipher.swift
//  PhotoAIStudio
//
//  Copia de seguridad cifrada con AES-256-GCM (CryptoKit).
//  La clave se deriva de una contraseña con PBKDF2 en el propio dispositivo;
//  sin esa contraseña el archivo no se puede abrir, ni por la app.
//

import Foundation
import CryptoKit

enum BackupError: LocalizedError {
    case wrongPassphrase
    case corruptFile
    case unsupportedFormat

    var errorDescription: String? {
        switch self {
        case .wrongPassphrase: return "La contraseña de la copia no es correcta."
        case .corruptFile: return "El archivo de copia está dañado."
        case .unsupportedFormat: return "La copia no pertenece a Photo AI Studio (iOS)."
        }
    }
}

struct SealedBackup: Codable {
    var format: String
    var salt: Data
    var combined: Data
    var createdAt: Date
}

enum BackupCipher {
    static let format = "photo-ai-studio-ios-1"
    private static let iterations = 150_000

    static func seal(_ payload: Data, passphrase: String) throws -> Data {
        let salt = PasswordHasher.makeSalt()
        let keyBytes = PasswordHasher.derive(password: passphrase, salt: salt, iterations: iterations)
        let key = SymmetricKey(data: keyBytes)
        let sealed = try AES.GCM.seal(payload, using: key)
        guard let combined = sealed.combined else { throw BackupError.corruptFile }
        let envelope = SealedBackup(
            format: format,
            salt: salt,
            combined: combined,
            createdAt: Date()
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        return try encoder.encode(envelope)
    }

    static func open(_ data: Data, passphrase: String) throws -> Data {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let envelope = try? decoder.decode(SealedBackup.self, from: data) else {
            throw BackupError.corruptFile
        }
        guard envelope.format == format else { throw BackupError.unsupportedFormat }

        let keyBytes = PasswordHasher.derive(
            password: passphrase,
            salt: envelope.salt,
            iterations: iterations
        )
        let key = SymmetricKey(data: keyBytes)
        do {
            let box = try AES.GCM.SealedBox(combined: envelope.combined)
            return try AES.GCM.open(box, using: key)
        } catch {
            throw BackupError.wrongPassphrase
        }
    }
}
