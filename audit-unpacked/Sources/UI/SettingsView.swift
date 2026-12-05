//
//  SettingsView.swift
//  PhotoAIStudio
//

import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    @State private var showExport = false
    @State private var showImport = false
    @State private var showStatus = false
    @State private var passphrase = ""
    @State private var restorePassphrase = ""
    @State private var backupURL: URL?
    @State private var message: String?
    @State private var error: String?
    @State private var importingFile = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    accountCard
                    privacy
                    backup
                    appSection
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .screenBackground()
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showExport) { exportSheet }
            .sheet(isPresented: $showImport) { importSheet }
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
            .fileImporter(isPresented: $importingFile, allowedContentTypes: [.data]) { result in
                handleImport(result)
            }
        }
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(String((model.currentAccount?.name.first ?? "?")))
                    .font(.display(20))
                    .foregroundStyle(Palette.gold)
                    .frame(width: 48, height: 48)
                    .background(Palette.ivory)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Palette.champagne.opacity(0.5)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.currentAccount?.name ?? "—").font(.system(size: 14))
                    Text(model.currentAccount?.email ?? "").font(.system(size: 11.5)).foregroundStyle(Palette.inkSoft)
                }
                Spacer()
                Text("LOCAL").font(.system(size: 9, weight: .semibold)).tracking(1)
                    .foregroundStyle(Palette.inkSoft)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Palette.ivory).clipShape(Capsule())
                    .overlay(Capsule().stroke(Palette.line))
            }
            HStack(spacing: 8) {
                stat("\(model.libraryPhotos.filter { $0.role == .original }.count)", "originales")
                stat("\(model.libraryPhotos.filter { $0.role == .version }.count)", "versiones")
                stat("\(model.references.count)", "referencias")
            }
            Text("\(ByteCountFormatter.string(fromByteCount: model.storageSize(), countStyle: .file)) en fotografías · \(model.projects.count) proyectos · perfil v\(model.profile?.version ?? 1)")
                .font(.system(size: 10.5))
                .foregroundStyle(Palette.inkSoft)
        }
        .padding(16)
        .card()
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps(text: "Privacidad")
            Text("Autorizar proveedores externos")
                .font(.system(size: 13))
            Text("Solo para funciones generativas que no pueden ejecutarse en el iPhone. Ninguna foto se envía automáticamente: cada operación pedirá confirmación y mostrará el coste. Ahora mismo no hay ningún proveedor conectado.")
                .font(.system(size: 11.5))
                .foregroundStyle(Palette.inkSoft)
            VStack(alignment: .leading, spacing: 6) {
                Label("Cómo se protege", systemImage: "shield")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Palette.inkSoft)
                bullet("Contraseña con PBKDF2-SHA256; el verificador vive en el Llavero, nunca en texto plano.")
                bullet("Cada cuenta tiene su carpeta privada con protección completa de datos.")
                bullet("Análisis facial con Vision dentro del iPhone, sin descargas ni servidores.")
                bullet("Los originales no se sobrescriben nunca.")
            }
            .padding(12)
            .background(Palette.ivory)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(16)
        .card()
    }

    private var backup: some View {
        VStack(alignment: .leading, spacing: 10) {
            SmallCaps(text: "Copia de seguridad cifrada")
            Text("AES-256-GCM con una contraseña que eliges tú. Sin esa contraseña el archivo no se puede abrir, ni siquiera desde la app. Incluye biblioteca, proyectos y Perfil Maestro.")
                .font(.system(size: 11.5))
                .foregroundStyle(Palette.inkSoft)
            Button {
                passphrase = ""
                backupURL = nil
                showExport = true
            } label: {
                Label("Exportar copia cifrada", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(OutlineButtonStyle())

            Button {
                restorePassphrase = ""
                showImport = true
            } label: {
                Label("Restaurar desde un archivo", systemImage: "arrow.down.doc")
            }
            .buttonStyle(OutlineButtonStyle())

            if let message {
                Text(message).font(.system(size: 11.5)).foregroundStyle(Color(red: 0.24, green: 0.42, blue: 0.21))
            }
            if let error {
                Text(error).font(.system(size: 11.5)).foregroundStyle(Palette.danger)
            }
        }
        .padding(16)
        .card()
    }

    private var appSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SmallCaps(text: "Aplicación").padding(.bottom, 8)
            Button {
                showStatus = true
            } label: {
                row("Estado de cada función", symbol: "info.circle")
            }
            Divider().overlay(Palette.line)
            Button {
                model.lock()
            } label: {
                row("Bloquear el estudio", symbol: "lock")
            }
            Divider().overlay(Palette.line)
            Button {
                model.signOut()
            } label: {
                row("Cerrar sesión", symbol: "rectangle.portrait.and.arrow.right", danger: true)
            }
        }
        .padding(16)
        .card()
    }

    private func row(_ title: String, symbol: String, danger: Bool = false) -> some View {
        HStack {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(danger ? Palette.danger : Palette.champagne)
            Text(title).font(.system(size: 13)).foregroundStyle(danger ? Palette.danger : Palette.ink)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.inkSoft)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.display(18))
            Text(label.uppercased()).font(.system(size: 8.5)).tracking(0.8).foregroundStyle(Palette.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Palette.ivory)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("·").foregroundStyle(Palette.inkSoft)
            Text(text).font(.system(size: 11)).foregroundStyle(Palette.inkSoft)
        }
    }

    private var exportSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Elige una contraseña para cifrar la copia. No la guardamos: si la pierdes, la copia es irrecuperable.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
                SecureField("Contraseña de la copia", text: $passphrase)
                    .padding()
                    .background(Palette.warm)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.line))

                if let backupURL {
                    ShareLink(item: backupURL) {
                        Text("Compartir o guardar el archivo")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Palette.ivory)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Palette.ink)
                            .clipShape(Capsule())
                    }
                } else {
                    Button("Crear copia cifrada") {
                        do {
                            backupURL = try model.makeBackupFile(passphrase: passphrase)
                            message = "Copia cifrada creada."
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                Spacer()
            }
            .padding(20)
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { showExport = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var importSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Introduce la contraseña de la copia y elige el archivo. Se añadirá a esta cuenta.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkSoft)
                SecureField("Contraseña de la copia", text: $restorePassphrase)
                    .padding()
                    .background(Palette.warm)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.line))
                Button("Elegir archivo") {
                    importingFile = true
                }
                .buttonStyle(PrimaryButtonStyle())
                if let error {
                    Text(error).font(.system(size: 12)).foregroundStyle(Palette.danger)
                }
                Spacer()
            }
            .padding(20)
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { showImport = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            self.error = error.localizedDescription
        case .success(let url):
            let needsScope = url.startAccessingSecurityScopedResource()
            defer { if needsScope { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                try model.restoreBackup(data: data, passphrase: restorePassphrase)
                message = "Copia restaurada en esta cuenta."
                error = nil
                showImport = false
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
