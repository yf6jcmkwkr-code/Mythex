//
//  RootView.swift
//  PhotoAIStudio
//

import SwiftUI

struct RootView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        ZStack {
            Palette.ivory.ignoresSafeArea()
            switch model.boot {
            case .loading:
                ProgressView().tint(Palette.champagne)
            case .welcome:
                WelcomeView()
            case .locked:
                LockView()
            case .ready:
                MainTabView()
            }
            if let busy = model.busy {
                Color.black.opacity(0.12).ignoresSafeArea()
                BusyOverlay(label: busy)
            }
        }
        .environmentObject(model)
        .preferredColorScheme(.light)
        .tint(Palette.gold)
        .alert("Aviso", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("Entendido", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

// MARK: - Portada

struct WelcomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showAuth = false
    @State private var mode: AuthMode = .register

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Palette.warm, Palette.ivory, Palette.nude.opacity(0.7)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                HStack(spacing: 10) {
                    Rectangle().fill(Palette.champagne).frame(width: 36, height: 1)
                    SmallCaps(text: "Perfil maestro")
                }
                Text("Photo\nAI Studio")
                    .font(.display(52))
                    .foregroundStyle(Palette.ink)
                    .lineSpacing(-4)
                    .padding(.top, 12)
                Text("Tu estudio fotográfico personal. Un Perfil Maestro privado aprende tu rostro y tu identidad visual para que cada edición siga siendo tú.")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.inkSoft)
                    .padding(.top, 14)

                HStack(spacing: 8) {
                    statTile("100%", "en tu iPhone")
                    statTile("1", "perfil para todo")
                    statTile("0", "originales alterados")
                }
                .padding(.top, 22)

                VStack(spacing: 10) {
                    Button("Crear mi cuenta") {
                        mode = .register
                        showAuth = true
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    if !model.accounts.isEmpty {
                        Button("Ya tengo cuenta") {
                            mode = .signIn
                            showAuth = true
                        }
                        .buttonStyle(OutlineButtonStyle())
                    }
                }
                .padding(.top, 24)

                Label {
                    Text("Las fotografías se quedan en este iPhone, aisladas por cuenta. Nada se envía a un servidor.")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.inkSoft)
                } icon: {
                    Image(systemName: "lock")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.gold)
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
        .fullScreenCover(isPresented: $showAuth) {
            AuthView(mode: mode)
                .environmentObject(model)
        }
    }

    private func statTile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.display(22))
            Text(label.uppercased())
                .font(.system(size: 9))
                .tracking(0.8)
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .card()
    }
}

// MARK: - Alta y acceso

enum AuthMode {
    case register
    case signIn
}

struct AuthView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let mode: AuthMode

    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var error: String?
    @State private var working = false

    private var isRegister: Bool { mode == .register }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SmallCaps(text: isRegister ? "Nueva cuenta" : "Acceso")
                    Text(isRegister ? "Tu espacio privado" : "Bienvenida de nuevo")
                        .font(.display(32))
                        .foregroundStyle(Palette.ink)
                    Text(isRegister
                         ? "La contraseña protege tu cuenta y tu Perfil Maestro. Se guarda como verificador en el Llavero del iPhone, nunca en texto plano."
                         : "Introduce tus datos para desbloquear tu biblioteca y tu Perfil Maestro.")
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.inkSoft)

                    if isRegister {
                        field("Nombre") {
                            TextField("Cómo quieres que te llame", text: $name)
                                .textContentType(.name)
                        }
                    }
                    field("Correo electrónico") {
                        TextField("tu@correo.com", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    field("Contraseña") {
                        SecureField("Mínimo 8 caracteres", text: $password)
                            .textContentType(isRegister ? .newPassword : .password)
                    }

                    if let error {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.danger)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(red: 0.97, green: 0.90, blue: 0.89))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    Button {
                        Task { await submit() }
                    } label: {
                        if working {
                            ProgressView().tint(Palette.ivory)
                        } else {
                            Text(isRegister ? "Crear cuenta" : "Entrar")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(working)
                    .padding(.top, 6)

                    Text("PBKDF2-SHA256 · \(PasswordHasher.defaultIterations.formatted()) iteraciones · verificador en el Llavero")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.inkSoft)
                }
                .padding(24)
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SmallCaps(text: label)
            content()
                .font(.system(size: 15))
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Palette.warm)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.line))
        }
    }

    private func submit() async {
        error = nil
        working = true
        defer { working = false }
        do {
            if isRegister {
                try await model.register(name: name, email: email, password: password)
            } else {
                try await model.signIn(email: email, password: password)
            }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Desbloqueo

struct LockView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selected: Account?
    @State private var password = ""
    @State private var error: String?
    @State private var working = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "lock")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Palette.champagne)
                .frame(width: 64, height: 64)
                .background(Palette.warm)
                .clipShape(Circle())
                .overlay(Circle().stroke(Palette.line))

            Text("Estudio bloqueado")
                .font(.display(30))
                .foregroundStyle(Palette.ink)
            Text("Introduce tu contraseña para acceder a tu biblioteca y a tu Perfil Maestro.")
                .font(.system(size: 13))
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            if model.accounts.count > 1 {
                Picker("Cuenta", selection: Binding(
                    get: { selected ?? model.accounts.first! },
                    set: { selected = $0 }
                )) {
                    ForEach(model.accounts) { account in
                        Text(account.email).tag(account)
                    }
                }
                .pickerStyle(.menu)
                .padding(.horizontal, 30)
            }

            SecureField("Contraseña", text: $password)
                .textContentType(.password)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Palette.warm)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.line))
                .padding(.horizontal, 28)

            if let error {
                Text(error).font(.system(size: 12)).foregroundStyle(Palette.danger)
            }

            Button {
                Task {
                    working = true
                    defer { working = false }
                    let account = selected ?? model.accounts.first
                    guard let account else { return }
                    let ok = await model.unlock(account, password: password)
                    if !ok { error = "Contraseña incorrecta." }
                }
            } label: {
                if working { ProgressView().tint(Palette.ivory) } else { Text("Desbloquear") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 28)
            .disabled(working)

            Button("Usar otra cuenta") { model.signOut() }
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSoft)
            Spacer()
        }
        .screenBackground()
        .onAppear {
            if selected == nil { selected = model.accounts.first }
        }
    }
}
