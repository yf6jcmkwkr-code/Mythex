//
//  DesignSystem.swift
//  PhotoAIStudio
//
//  Marfil, nude, champagne y tipografía editorial del proyecto original.
//

import SwiftUI

enum Palette {
    static let ivory = Color(red: 0.980, green: 0.965, blue: 0.941)
    static let warm = Color(red: 1.000, green: 0.992, blue: 0.980)
    static let nude = Color(red: 0.918, green: 0.875, blue: 0.827)
    static let nudeDeep = Color(red: 0.847, green: 0.765, blue: 0.690)
    static let champagne = Color(red: 0.776, green: 0.659, blue: 0.486)
    static let gold = Color(red: 0.541, green: 0.431, blue: 0.294)
    static let ink = Color(red: 0.169, green: 0.141, blue: 0.110)
    static let inkSoft = Color(red: 0.431, green: 0.380, blue: 0.341)
    static let line = Color(red: 0.894, green: 0.847, blue: 0.796)
    static let danger = Color(red: 0.549, green: 0.231, blue: 0.196)
}

extension Font {
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .regular, design: .serif)
    }

    static func label(_ size: CGFloat = 11) -> Font {
        .system(size: size, weight: .medium)
    }
}

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Palette.warm)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Palette.line, lineWidth: 1)
            )
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }

    func screenBackground() -> some View {
        background(Palette.ivory.ignoresSafeArea())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Palette.ivory)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Palette.ink.opacity(configuration.isPressed ? 0.85 : 1))
            .clipShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Palette.warm)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Palette.line, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct SmallCaps: View {
    var text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .medium))
            .tracking(2.2)
            .foregroundStyle(Palette.gold)
    }
}

struct StatusBadge: View {
    var status: FeatureStatus

    private var tone: Color {
        switch status {
        case .ready: return Color(red: 0.24, green: 0.42, blue: 0.21)
        case .partial: return Palette.gold
        case .provider, .pending: return Color(red: 0.54, green: 0.42, blue: 0.12)
        case .blocked: return Palette.danger
        }
    }

    private var background: Color {
        switch status {
        case .ready: return Color(red: 0.91, green: 0.95, blue: 0.90)
        case .partial: return Palette.champagne.opacity(0.18)
        case .provider, .pending: return Color(red: 0.98, green: 0.95, blue: 0.87)
        case .blocked: return Color(red: 0.97, green: 0.90, blue: 0.89)
        }
    }

    var body: some View {
        Text(status.shortTitle.uppercased())
            .font(.system(size: 9.5, weight: .semibold))
            .tracking(1.1)
            .foregroundStyle(tone)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(background)
            .clipShape(Capsule())
    }
}

struct TraitBadge: View {
    var source: TraitSource

    var body: some View {
        let tone: Color = source == .observed
            ? Color(red: 0.24, green: 0.42, blue: 0.21)
            : source == .estimated ? Palette.gold : Palette.inkSoft
        Text(source.title.uppercased())
            .font(.system(size: 9, weight: .semibold))
            .tracking(1)
            .foregroundStyle(tone)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Palette.ivory)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Palette.line, lineWidth: 1))
    }
}

struct BusyOverlay: View {
    var label: String

    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
                .tint(Palette.champagne)
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: 280)
        .card()
        .transition(.opacity)
    }
}
