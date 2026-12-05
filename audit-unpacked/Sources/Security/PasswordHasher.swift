//
//  PasswordHasher.swift
//  PhotoAIStudio
//
//  PBKDF2-HMAC-SHA256 implementado sobre CryptoKit: sin dependencias externas.
//  La contraseña nunca se guarda; solo su verificador derivado, y ese verificador
//  vive en el Llavero (ver Keychain.swift), no en el sistema de archivos.
//

import Foundation
import CryptoKit
import Security

enum PasswordHasher {
    /// 120.000 iteraciones: equilibrado para el Secure Enclave de un iPhone moderno.
    static let defaultIterations = 120_000
    private static let derivedLength = 32

    static func makeSalt() -> Data {
        var bytes = [UInt8](repeating: 0, count: 16)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "No se pudo generar la sal")
        return Data(bytes)
    }

    static func derive(password: String, salt: Data, iterations: Int) -> Data {
        let key = SymmetricKey(data: Data(password.utf8))
        let rounds = max(1, iterations)
        var derived = Data()
        var blockIndex: UInt32 = 1

        while derived.count < derivedLength {
            var index = blockIndex.bigEndian
            let indexData = withUnsafeBytes(of: &index) { Data($0) }
            var u = Data(HMAC<SHA256>.authenticationCode(for: salt + indexData, using: key))
            var t = u

            if rounds > 1 {
                for _ in 2...rounds {
                    u = Data(HMAC<SHA256>.authenticationCode(for: u, using: key))
                    for i in 0..<t.count {
                        t[i] ^= u[i]
                    }
                }
            }
            derived.append(t)
            blockIndex += 1
        }
        return derived.prefix(derivedLength)
    }

    static func matches(_ candidate: Data, _ stored: Data) -> Bool {
        guard candidate.count == stored.count else { return false }
        var difference: UInt8 = 0
        for i in 0..<candidate.count {
            difference |= candidate[i] ^ stored[i]
        }
        return difference == 0
    }
}
